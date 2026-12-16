// 带测速的直播源探针 Prober2：清单解析 + 首分片字节校验 + TTFB/吞吐/倍速
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

public class ProbeOut2 {
    public int Idx; public bool Ok; public int Status; public long Ttfb; public long Total;
    public long Bytes; public double Kbps; public double ReqKbps; public double Ratio; public double Dur;
    public string Ct; public string Kind; public string Verdict; public string Detail; public string Host;
}

public class Prober2 {
    HttpClient c;
    public Prober2(int maxConn) {
        var h = new SocketsHttpHandler();
        h.AllowAutoRedirect = true;
        h.MaxAutomaticRedirections = 5;
        h.AutomaticDecompression = DecompressionMethods.All;
        h.MaxConnectionsPerServer = maxConn;
        h.ConnectTimeout = TimeSpan.FromSeconds(4);
        h.UseCookies = false;
        h.PooledConnectionLifetime = TimeSpan.FromMinutes(1);
        h.SslOptions.RemoteCertificateValidationCallback = delegate { return true; };
        c = new HttpClient(h);
        c.Timeout = Timeout.InfiniteTimeSpan;
        c.DefaultRequestVersion = HttpVersion.Version11;
        c.DefaultRequestHeaders.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36");
        c.DefaultRequestHeaders.TryAddWithoutValidation("Accept", "*/*");
    }

    class Resp {
        public HttpResponseMessage M; public byte[] B; public long Ttfb; public long Ms; public long ReadMs; public string Err;
    }

    // timeoutSec: 整次请求上限；bodyMs: 收到响应头后最多读多久（测速窗口）；maxBytes: 最多读多少
    async Task<Resp> Fetch(string url, int maxBytes, int timeoutSec, int bodyMs) {
        var o = new Resp(); var sw = Stopwatch.StartNew();
        var cts = new CancellationTokenSource(TimeSpan.FromSeconds(timeoutSec));
        var ms = new MemoryStream();
        try {
            var req = new HttpRequestMessage(HttpMethod.Get, url);
            req.Headers.TryAddWithoutValidation("Range", "bytes=0-" + (maxBytes - 1));
            o.M = await c.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
            o.Ttfb = sw.ElapsedMilliseconds;
            if ((int)o.M.StatusCode < 400) {
                using (var s = await o.M.Content.ReadAsStreamAsync(cts.Token).ConfigureAwait(false)) {
                    var buf = new byte[16384];
                    var rsw = Stopwatch.StartNew();
                    while (ms.Length < maxBytes && !cts.IsCancellationRequested) {
                        if (rsw.ElapsedMilliseconds >= bodyMs) break;
                        int n = await s.ReadAsync(buf, 0, (int)Math.Min(buf.Length, maxBytes - ms.Length), cts.Token).ConfigureAwait(false);
                        if (n <= 0) break;
                        ms.Write(buf, 0, n);
                    }
                    o.ReadMs = rsw.ElapsedMilliseconds;
                }
            }
        } catch (OperationCanceledException) { o.Err = "TIMEOUT"; }
        catch (HttpRequestException ex) { o.Err = "HTTPERR:" + Short(ex); }
        catch (Exception ex) { o.Err = "ERR:" + Short(ex); }
        finally { o.B = ms.ToArray(); if (o.ReadMs == 0) o.ReadMs = Math.Max(1, sw.ElapsedMilliseconds - o.Ttfb); }
        o.Ms = sw.ElapsedMilliseconds;
        return o;
    }

    static string Short(Exception ex) {
        var m = ex.Message ?? ""; var i = m.IndexOf("(");
        if (i > 0) m = m.Substring(0, i);
        if (m.Length > 60) m = m.Substring(0, 60);
        return m.Trim();
    }

    static string Sniff(byte[] b) {
        if (b == null || b.Length < 16) return "too-small";
        if (b[0] == 0x47 && (b.Length < 200 || b[188] == 0x47)) return "mpegts";
        for (int off = 0; off < 3 && off + 376 < b.Length; off++)
            if (b[off] == 0x47 && b[off + 188] == 0x47 && b[off + 376] == 0x47) return "mpegts";
        if (b[0] == 'F' && b[1] == 'L' && b[2] == 'V') return "flv";
        if (b.Length > 12) {
            var tag = Encoding.ASCII.GetString(b, 4, 4);
            if (tag == "ftyp" || tag == "styp" || tag == "moof") return "fmp4";
        }
        if (b[0] == 0xFF && (b[1] & 0xF0) == 0xF0) return "adts";
        if (b[0] == 0x00 && b[1] == 0x00 && b[2] == 0x01) return "mpegps";
        if (b[0] == 0x1A && b[1] == 0x45 && b[2] == 0xDF && b[3] == 0xA3) return "webm";
        return "unknown";
    }

    static bool LooksText(byte[] b) {
        if (b == null || b.Length < 16) return false;
        int n = Math.Min(b.Length, 512); int printable = 0;
        for (int i = 0; i < n; i++) { byte c = b[i]; if (c == 9 || c == 10 || c == 13 || (c >= 32 && c < 127)) printable++; }
        if (printable < n * 0.9) return false;
        var s = Encoding.UTF8.GetString(b, 0, n).ToLowerInvariant();
        return s.Contains("<html") || s.Contains("<!doctype") || s.Contains("not found") || s.Contains("bad request")
            || s.Contains("access denied") || s.Contains("403") || s.Contains("\"error\"") || s.Contains("upstream");
    }

    static bool StartsExtM3u(byte[] b) {
        if (b == null || b.Length < 7) return false;
        var t = Encoding.UTF8.GetString(b, 0, Math.Min(b.Length, 16));
        return t.StartsWith("#EXTM3U");
    }

    static bool IsM3u(string url, string ct, byte[] head) {
        if (!string.IsNullOrEmpty(ct) && ct.IndexOf("mpegurl", StringComparison.OrdinalIgnoreCase) >= 0) return true;
        var p = url.Split('?')[0].ToLowerInvariant();
        if (p.EndsWith(".m3u8") || p.EndsWith(".m3u")) return true;
        return StartsExtM3u(head);
    }

    static string FirstUri(string text, out bool isMaster, out double dur) {
        isMaster = text.IndexOf("#EXT-X-STREAM-INF", StringComparison.OrdinalIgnoreCase) >= 0;
        dur = 0; double lastDur = 0;
        foreach (var raw in text.Split('\n')) {
            var l = raw.Trim();
            if (l.Length == 0) continue;
            if (l.StartsWith("#EXTINF:")) {
                var v = l.Substring(8);
                int ci = v.IndexOf(',');
                if (ci >= 0) v = v.Substring(0, ci);
                double d;
                if (double.TryParse(v.Trim(), System.Globalization.NumberStyles.Float, System.Globalization.CultureInfo.InvariantCulture, out d)) lastDur = d;
                continue;
            }
            if (l.StartsWith("#")) continue;
            dur = lastDur;
            return l;
        }
        return null;
    }

    static string Resolve(string baseUrl, string rel) {
        if (rel.StartsWith("http://") || rel.StartsWith("https://")) return rel;
        try { return new Uri(new Uri(baseUrl), rel).AbsoluteUri; } catch { return null; }
    }

    public ProbeOut2[] Run(string[] urls, int conc) {
        var outs = new ProbeOut2[urls.Length];
        var sem = new SemaphoreSlim(conc);
        var tasks = new Task[urls.Length];
        for (int i = 0; i < urls.Length; i++) {
            int idx = i;
            tasks[i] = Task.Run(async () => {
                await sem.WaitAsync().ConfigureAwait(false);
                try { outs[idx] = await One(urls[idx]).ConfigureAwait(false); outs[idx].Idx = idx; }
                catch (Exception ex) { outs[idx] = new ProbeOut2 { Idx = idx, Verdict = "ERR", Detail = Short(ex) }; }
                finally { sem.Release(); }
            });
        }
        Task.WaitAll(tasks);
        return outs;
    }

    static string GetHost(string url) { try { return new Uri(url).Host; } catch { return ""; } }

    async Task<ProbeOut2> One(string url) {
        var r = new ProbeOut2(); r.Verdict = "FAIL"; r.Host = GetHost(url);
        var a = await Fetch(url, 262144, 8, 2500).ConfigureAwait(false);
        if (a.M != null) r.Status = (int)a.M.StatusCode;
        r.Ttfb = a.Ttfb; r.Total = a.Ms;
        r.Ct = (a.M != null && a.M.Content.Headers.ContentType != null) ? a.M.Content.Headers.ContentType.ToString() : "";
        if (a.Err != null) {
            bool usable = a.B != null && a.B.Length > 32 && (StartsExtM3u(a.B) || IsM3u(url, r.Ct, a.B));
            if (!usable) { r.Verdict = a.Err.StartsWith("TIMEOUT") ? "TIMEOUT" : a.Err; return r; }
        }
        if (a.M != null && (int)a.M.StatusCode >= 400) { r.Verdict = "HTTP" + (int)a.M.StatusCode; return r; }
        if (r.Ct.IndexOf("text/html", StringComparison.OrdinalIgnoreCase) >= 0) { r.Verdict = "HTML_PAGE"; return r; }

        if (IsM3u(url, r.Ct, a.B) || StartsExtM3u(a.B)) return await Playlist(r, url, a.B, 0).ConfigureAwait(false);

        var k = Sniff(a.B); r.Kind = k; r.Bytes = a.B.Length;
        if (k == "too-small") { r.Verdict = "TOO_SMALL"; return r; }
        if (k == "unknown") { r.Verdict = LooksText(a.B) ? "TEXT_NOT_MEDIA" : "NONMEDIA"; return r; }
        r.Kbps = a.B.Length * 8.0 / 1000.0 / Math.Max(0.05, a.ReadMs / 1000.0);
        r.Ok = true; r.Verdict = "OK"; return r;
    }

    async Task<ProbeOut2> Playlist(ProbeOut2 r, string url, byte[] body, int depth) {
        if (depth > 2) { r.Verdict = "NEST_TOO_DEEP"; return r; }
        var text = Encoding.UTF8.GetString(body);
        if (!text.Contains("#EXTINF") && !text.Contains("#EXT-X-STREAM-INF")) { r.Verdict = "EMPTY_PLAYLIST"; return r; }
        bool master; double dur; var uri = FirstUri(text, out master, out dur);
        if (uri == null) { r.Verdict = "EMPTY_PLAYLIST"; return r; }
        var u1 = Resolve(url, uri); if (u1 == null) { r.Verdict = "BAD_URI"; return r; }

        if (master) {
            var m2 = await Fetch(u1, 262144, 8, 2500).ConfigureAwait(false);
            if (m2.B == null || m2.B.Length < 16 || (m2.M != null && (int)m2.M.StatusCode >= 400)) { r.Verdict = "VARIANT_FAIL"; return r; }
            r.Ttfb += m2.Ttfb; r.Total += m2.Ms;
            return await Playlist(r, u1, m2.B, depth + 1).ConfigureAwait(false);
        }

        // 分片：最多读 512KB 或 4 秒，计算吞吐
        var g = await Fetch(u1, 524288, 9, 4000).ConfigureAwait(false);
        if (g.Err != null && (g.B == null || g.B.Length < 512)) { r.Verdict = "SEG_" + g.Err; return r; }
        if (g.M != null && (int)g.M.StatusCode >= 400) { r.Verdict = "SEG_HTTP" + (int)g.M.StatusCode; return r; }
        if (StartsExtM3u(g.B)) return await Playlist(r, u1, g.B, depth + 1).ConfigureAwait(false);

        var kind = Sniff(g.B); r.Kind = kind; r.Bytes = g.B.Length; r.Total += g.Ms; r.Dur = dur;
        if (g.B.Length < 512) { r.Verdict = "SEG_TOO_SMALL"; return r; }
        if (kind == "unknown") {
            if (LooksText(g.B)) { r.Verdict = "SEG_TEXT"; return r; }
            r.Ok = g.B.Length >= 4096;
            r.Verdict = r.Ok ? "OK_OPAQUE" : "SEG_SMALL_OPAQUE";
        } else { r.Ok = true; r.Verdict = "OK"; }
        if (r.Ok) {
            r.Kbps = g.B.Length * 8.0 / 1000.0 / Math.Max(0.05, g.ReadMs / 1000.0);
            if (dur > 0) { r.ReqKbps = g.B.Length * 8.0 / 1000.0 / dur; r.Ratio = r.Kbps / r.ReqKbps; }
        }
        return r;
    }
}
package space.sokki;

import android.app.job.JobInfo;
import android.app.job.JobScheduler;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.util.UUID;

/** ログへの追記と同期。変換規則は Blood 側にあり、ここはファイルと通信だけを扱う。 */
final class Core {
    static { System.loadLibrary("sokki"); }
    private static final Object SYNC = new Object(), STATE = new Object();
    private static boolean syncing, again;
    private static final int MAX_REPLY = 16 * 1024 * 1024;
    private static Context app;
    static volatile Runnable listener, restyle;

    private Core() {}

    private static native byte[] line(byte[] id, byte[] text, long now);
    private static native byte[] push(byte[] log);
    private static native byte[] settle(byte[] log, byte[] sent, byte[] reply);

    static synchronized void start(Context c) {
        if (app != null) return;
        app = c.getApplicationContext();
    }

    static SharedPreferences prefs() { return app.getSharedPreferences("sokki", Context.MODE_PRIVATE); }
    static boolean paired() { return !prefs().getString("url", "").isEmpty(); }
    private static File log() { return new File(app.getFilesDir(), "log.jsonl"); }

    private static byte[] read() throws IOException { return log().exists() ? Files.readAllBytes(log().toPath()) : new byte[0]; }

    private static void append(byte[] data, int from) throws IOException {
        if (data.length == from) return;
        try (FileOutputStream out = new FileOutputStream(log(), true)) {
            // 前の書き込みが途中で切れていても混ざらないよう、改行から始める。1回の write で書き、他の追記と交ざらないようにする。
            byte[] whole = new byte[data.length - from + 1];
            whole[0] = '\n';
            System.arraycopy(data, from, whole, 1, data.length - from);
            out.write(whole);
            out.getFD().sync();
        }
    }

    /** 端末に書き終えてから戻る。空白だけ、または長すぎるときは false。 */
    static boolean save(String text) throws IOException {
        byte[] id = UUID.randomUUID().toString().replace("-", "").getBytes(StandardCharsets.UTF_8);
        byte[] l = line(id, text.getBytes(StandardCharsets.UTF_8), System.currentTimeMillis());
        if (l == null) return false;
        append(l, 0);
        schedule();
        notifyList();
        return true;
    }

    /** 同期中なら、終わる前にもう一周させる。同じ番号のジョブを入れ直すと、実行中のジョブが止められるため。 */
    static void schedule() {
        if (!paired()) return;
        synchronized (STATE) { if (syncing) { again = true; return; } }
        JobInfo.Builder b = new JobInfo.Builder(1, new ComponentName(app, SyncJob.class)).setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY);
        if (Build.VERSION.SDK_INT >= 31) b.setExpedited(true); else b.setOverrideDeadline(0);
        app.getSystemService(JobScheduler.class).schedule(b.build());
    }

    /** 未送信がなくなり、サーバーの続きも読み終えたら true。 */
    static boolean sync() {
        synchronized (SYNC) {
            int state = 1;
            synchronized (STATE) { syncing = true; again = false; }
            try {
                for (int i = 0; paired() && i < 200; i++) {
                    byte[] sent = push(read());
                    byte[] reply = post(sent);
                    byte[] add = settle(read(), sent, reply);
                    if (add == null) throw new IOException("bad reply");
                    append(add, 1);
                    synchronized (STATE) {
                        if (add[0] == '0' && !again) { state = 0; syncing = false; break; }
                        again = false;
                    }
                }
            } catch (IOException | RuntimeException e) {
                String why = String.valueOf(e.getMessage());
                state = why.equals("HTTP 401") ? 2 : why.startsWith("HTTP ") ? 3 : 1;
                android.util.Log.w("sokki", "sync: " + e.getMessage());
            }
            synchronized (STATE) { syncing = false; }
            prefs().edit().putInt("sync", state).apply();
            notifyList();
            // 合言葉が違うままの再試行は意味がないので、次に開くか書くまで待つ。
            return state == 0 || state == 2;
        }
    }

    private static byte[] post(byte[] body) throws IOException {
        HttpURLConnection c = (HttpURLConnection) new URL(prefs().getString("url", "") + "/sync").openConnection();
        try {
            c.setConnectTimeout(5000);
            c.setReadTimeout(15000);
            c.setInstanceFollowRedirects(false);
            c.setRequestMethod("POST");
            c.setRequestProperty("Authorization", "Bearer " + prefs().getString("token", ""));
            c.setRequestProperty("Content-Type", "application/json");
            c.setDoOutput(true);
            c.setFixedLengthStreamingMode(body.length);
            c.getOutputStream().write(body);
            if (c.getResponseCode() != 200) throw new IOException("HTTP " + c.getResponseCode());
            java.io.ByteArrayOutputStream out = new java.io.ByteArrayOutputStream();
            byte[] buf = new byte[16384];
            java.io.InputStream in = c.getInputStream();
            for (int n; (n = in.read(buf)) > 0; ) {
                if (out.size() + n > MAX_REPLY) throw new IOException("reply too large");
                out.write(buf, 0, n);
            }
            return out.toByteArray();
        } finally { c.disconnect(); }
    }

    private static void notifyList() { Runnable r = listener; if (r != null) r.run(); }

    // --- Blood の描画スレッドから呼ばれる。
    @SuppressWarnings("unused") private static void changed(byte[] none) { schedule(); }
    @SuppressWarnings("unused") private static void look(byte[] none) {
        Runnable r = restyle;
        if (r != null) r.run();
        CaptureWidget.refresh(app);
    }
    @SuppressWarnings("unused") private static void openUrl(byte[] url) {
        Uri u = Uri.parse(new String(url, StandardCharsets.UTF_8));
        if (!"https".equals(u.getScheme()) && !"http".equals(u.getScheme())) return;
        try { app.startActivity(new Intent(Intent.ACTION_VIEW, u).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }
        catch (android.content.ActivityNotFoundException e) { android.util.Log.w("sokki", "no browser"); }
    }
}

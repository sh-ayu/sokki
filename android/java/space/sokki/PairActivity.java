package space.sokki;

import android.app.Activity;
import android.app.AlertDialog;
import android.net.Uri;
import android.os.Bundle;

/** sokki://pair?u=…&t=… を受け取り、確認してから同期先を設定する。 */
public final class PairActivity extends Activity {
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        Core.start(this);
        Uri data = getIntent().getData();
        String url = data == null ? null : data.getQueryParameter("u"), token = data == null ? null : data.getQueryParameter("t");
        Uri u = Uri.parse(url == null ? "" : url);
        // 平文 HTTP は OS の既定で拒否されるが、設定の時点でも断る。
        if (!"https".equals(u.getScheme()) || u.getHost() == null || token == null || !token.matches("[0-9a-f]{64}")) { finish(); return; }
        String base = "https://" + u.getEncodedAuthority();
        String now = Core.prefs().getString("url", "");
        boolean moving = !now.isEmpty() && !now.equals(base);
        new AlertDialog.Builder(this)
            .setTitle(moving ? "同期先を変えますか？" : "このサーバーと同期しますか？")
            .setMessage((moving ? "今: " + Uri.parse(now).getHost() + "\n新しい同期先: " : "") + u.getHost()
                + "\n\n端末内のすべてのメモが、このサーバーに送られます。自分で表示した QR でなければ、キャンセルしてください。")
            .setPositiveButton(moving ? "変える" : "同期する", (d, w) -> {
                Core.prefs().edit().putString("url", base).putString("token", token).commit();
                Core.schedule();
                startActivity(new android.content.Intent(this, ListActivity.class));
            })
            .setNegativeButton("キャンセル", null)
            .setOnDismissListener(d -> finish())
            .show();
    }
}

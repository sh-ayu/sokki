package space.sokki;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.widget.Toast;

/** 共有メニューから画面を出さずに保存する。 */
public final class ShareActivity extends Activity {
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        Core.start(this);
        CharSequence body = getIntent().getCharSequenceExtra(Intent.EXTRA_TEXT);
        String subject = getIntent().getStringExtra(Intent.EXTRA_SUBJECT);
        String text = body == null ? "" : body.toString().trim();
        if (subject != null && !subject.trim().isEmpty() && !text.contains(subject.trim())) text = subject.trim() + " " + text;
        String said = "保存しました";
        try { if (!Core.save(text)) said = text.isEmpty() ? "保存できる文字がありません" : "長すぎて保存できません"; }
        catch (java.io.IOException e) { said = "保存できませんでした"; }
        Toast.makeText(getApplicationContext(), said, Toast.LENGTH_SHORT).show();
        finish();
    }
}

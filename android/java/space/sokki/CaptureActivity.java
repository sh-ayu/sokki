package space.sokki;

import android.app.Activity;
import android.os.Bundle;
import android.text.InputType;
import android.view.Gravity;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.FrameLayout;
import android.widget.Toast;

/** キーボードの上に出る1行。完了で保存し、外を触るか戻ると下書きを残して閉じる。 */
public final class CaptureActivity extends Activity {
    private EditText text;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        float dp = getResources().getDisplayMetrics().density;
        if (android.os.Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        Look look = Look.read(this);
        text = new EditText(this);
        text.setHint(R.string.hint);
        text.setTextColor(look.ink);
        text.setHintTextColor(look.quiet);
        text.setTextSize(24);
        text.setTypeface(look.text(this));
        text.setBackgroundResource(R.drawable.sheet_bg);
        text.getBackground().mutate().setTint(look.ground);
        if (android.os.Build.VERSION.SDK_INT >= 29 && text.getTextCursorDrawable() != null) text.getTextCursorDrawable().mutate().setTint(look.mark);
        getWindow().setNavigationBarColor(look.ground);
        if (look.light) getWindow().getDecorView().setSystemUiVisibility(android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        int x = (int) (24 * dp), y = (int) (18 * dp);
        text.setPadding(x, y, x, y);
        text.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        // 1行入力の Enter を保存に使いつつ、長い文は折り返して見せる。
        text.setHorizontallyScrolling(false);
        text.setMaxLines(6);
        text.setImeOptions(EditorInfo.IME_ACTION_DONE);
        text.setOnEditorActionListener((v, action, event) -> {
            if (event != null && event.getAction() != android.view.KeyEvent.ACTION_DOWN) return true;
            save();
            return true;
        });
        FrameLayout root = new FrameLayout(this);
        root.setOnClickListener(v -> finish());
        root.addView(text, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM));
        root.setOnApplyWindowInsetsListener((v, i) -> {
            int bottom = android.os.Build.VERSION.SDK_INT >= 30
                ? i.getInsets(WindowInsets.Type.ime() | WindowInsets.Type.navigationBars()).bottom : i.getSystemWindowInsetBottom();
            v.setPadding(0, 0, 0, bottom);
            return i;
        });
        setContentView(root);
        text.requestFocus();
        String draft = getPreferences(MODE_PRIVATE).getString("draft", "");
        text.setText(draft);
        text.setSelection(draft.length());
        // 入力欄を出し終えてから読み込み、最初の表示を遅らせない。
        text.post(() -> Core.start(this));
    }

    private void save() {
        Core.start(this);
        String s = text.getText().toString();
        if (!s.trim().isEmpty()) {
            try {
                if (!Core.save(s)) { fail("長すぎて保存できません"); return; }
            } catch (java.io.IOException e) { fail("保存できませんでした"); return; }
        }
        text.setText("");
        finish();
    }

    private void fail(String why) { Toast.makeText(this, why, Toast.LENGTH_LONG).show(); }

    @Override protected void onPause() {
        getPreferences(MODE_PRIVATE).edit().putString("draft", text.getText().toString()).apply();
        super.onPause();
    }

    @Override public void finish() { super.finish(); overridePendingTransition(0, 0); }
}

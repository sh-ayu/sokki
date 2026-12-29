package space.sokki;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.TextView;
import java.nio.charset.StandardCharsets;
import org.bloodlang.ui.BloodView;

/** 一覧。中身は Blood が描き、書くボタンだけを重ねる。 */
public final class ListActivity extends Activity {
    private static final int RESUMED = 1, CHANGED = 2;
    private BloodView view;
    private TextView write;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        Core.start(this);
        if (android.os.Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        view = new BloodView(this, BloodView.Blending.SRGB);
        view.setId(R.id.blood);
        FrameLayout root = new FrameLayout(this);
        root.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
        float dp = getResources().getDisplayMetrics().density;
        write = new TextView(this);
        write.setText(R.string.write);
        write.setTextSize(17);
        write.setGravity(Gravity.CENTER);
        write.setPadding((int) (26 * dp), 0, (int) (26 * dp), 0);
        write.setAccessibilityDelegate(new android.view.View.AccessibilityDelegate() {
            @Override public void onInitializeAccessibilityNodeInfo(android.view.View v, android.view.accessibility.AccessibilityNodeInfo i) {
                super.onInitializeAccessibilityNodeInfo(v, i);
                i.setClassName("android.widget.Button");
            }
        });
        write.setOnClickListener(v -> startActivity(new Intent(this, CaptureActivity.class)));
        FrameLayout.LayoutParams p = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, (int) (54 * dp), Gravity.BOTTOM | Gravity.END);
        root.addView(write, p);
        write.setOnApplyWindowInsetsListener((v, i) -> {
            int m = (int) (20 * dp);
            p.setMargins(0, 0, m + i.getSystemWindowInsetRight(), m + i.getSystemWindowInsetBottom());
            v.setLayoutParams(p);
            return i;
        });
        setContentView(root);
        dress();
        Core.listener = () -> tell(CHANGED);
        Core.restyle = () -> runOnUiThread(this::dress);
        view.post(() -> tell(RESUMED));
    }

    /** Blood が描かない部分（書くボタン、背景、ステータスバー）を選んだ見た目に合わせる。 */
    private void dress() {
        Look look = Look.read(this);
        write.setTypeface(look.bold(this));
        write.setTextColor(look.ground);
        android.graphics.drawable.GradientDrawable shape = new android.graphics.drawable.GradientDrawable();
        shape.setColor(look.mark);
        shape.setCornerRadius(27 * getResources().getDisplayMetrics().density);
        write.setBackground(new android.graphics.drawable.RippleDrawable(android.content.res.ColorStateList.valueOf(look.ground & 0x33FFFFFF), shape, null));
        getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(look.ground));
        view.setDarkStatusBarIcons(look.light);
    }

    private void tell(int code) {
        byte[] dir = getFilesDir().getPath().getBytes(StandardCharsets.UTF_8);
        byte[] data = new byte[dir.length + 6];
        int zone = java.util.TimeZone.getDefault().getOffset(System.currentTimeMillis()) / 60000;
        java.nio.ByteBuffer.wrap(data).order(java.nio.ByteOrder.LITTLE_ENDIAN).putInt(2, zone);
        data[0] = (byte) (Core.paired() ? 1 : 0);
        data[1] = (byte) Core.prefs().getInt("sync", 0);
        System.arraycopy(dir, 0, data, 6, dir.length);
        view.postEvent(code, data);
    }

    @Override protected void onResume() { super.onResume(); tell(RESUMED); Core.schedule(); }
    @Override protected void onDestroy() { Core.listener = null; Core.restyle = null; super.onDestroy(); }
}

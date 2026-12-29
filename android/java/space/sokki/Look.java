package space.sokki;

import android.content.Context;
import android.graphics.Typeface;
import java.io.File;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import org.json.JSONException;
import org.json.JSONObject;

/** 設定画面で選んだ見た目。Blood が書いた look.json を読むだけで、色の一覧は持たない。 */
final class Look {
    final int ground, ink, quiet, mark;
    final boolean light;
    private final String text, bold;

    private Look(int ground, int ink, int quiet, int mark, boolean light, String text, String bold) {
        this.ground = ground; this.ink = ink; this.quiet = quiet; this.mark = mark; this.light = light; this.text = text; this.bold = bold;
    }

    /** まだ選んでいないか、読めないときは既定の見た目。 */
    static Look read(Context c) {
        File f = new File(c.getFilesDir(), "look.json");
        if (f.exists()) try {
            JSONObject o = new JSONObject(new String(Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8));
            return new Look(solid(o, "ground"), solid(o, "ink"), solid(o, "quiet"), solid(o, "mark"), o.getBoolean("light"), o.getString("text"), o.getString("bold"));
        } catch (IOException | JSONException e) { android.util.Log.w("sokki", "look: " + e.getMessage()); }
        return new Look(c.getColor(R.color.ground), c.getColor(R.color.ink), c.getColor(R.color.quiet), c.getColor(R.color.mark), false,
            "GenInterfaceJP-Medium.ttf", "GenInterfaceJP-Bold.ttf");
    }

    private static int solid(JSONObject o, String key) throws JSONException { return 0xFF000000 | o.getInt(key); }

    Typeface text(Context c) { return text.isEmpty() ? Typeface.DEFAULT : Typeface.createFromAsset(c.getAssets(), "fonts/" + text); }
    Typeface bold(Context c) { return bold.isEmpty() ? Typeface.DEFAULT_BOLD : Typeface.createFromAsset(c.getAssets(), "fonts/" + bold); }
}

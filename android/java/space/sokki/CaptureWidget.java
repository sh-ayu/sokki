package space.sokki;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.content.Intent;
import android.widget.RemoteViews;

public final class CaptureWidget extends AppWidgetProvider {
    @Override public void onUpdate(Context c, AppWidgetManager m, int[] ids) {
        RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.widget);
        Intent i = new Intent(c, CaptureActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        v.setOnClickPendingIntent(R.id.write, PendingIntent.getActivity(c, 0, i, PendingIntent.FLAG_IMMUTABLE));
        Look look = Look.read(c);
        v.setInt(R.id.sheet, "setColorFilter", look.ground);
        v.setTextColor(R.id.hint, look.quiet);
        m.updateAppWidget(ids, v);
    }

    /** 見た目を変えたとき、置いてあるウィジェットにも反映する。 */
    static void refresh(Context c) {
        AppWidgetManager m = AppWidgetManager.getInstance(c);
        int[] ids = m == null ? null : m.getAppWidgetIds(new android.content.ComponentName(c, CaptureWidget.class));
        if (ids != null && ids.length > 0) new CaptureWidget().onUpdate(c, m, ids);
    }
}

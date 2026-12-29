package space.sokki;

import android.app.job.JobParameters;
import android.app.job.JobService;

public final class SyncJob extends JobService {
    @Override public boolean onStartJob(JobParameters p) {
        Core.start(this);
        new Thread(() -> jobFinished(p, !Core.sync()), "sokki-sync").start();
        return true;
    }
    @Override public boolean onStopJob(JobParameters p) { return true; }
}

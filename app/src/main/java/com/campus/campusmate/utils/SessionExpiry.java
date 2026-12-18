package com.campus.campusmate.utils;

import android.content.Context;
import android.content.Intent;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;

import com.campus.campusmate.activities.LoginActivity;
import com.campus.campusmate.activities.WelcomeActivity;
import com.campus.campusmate.services.LiveUpdates;
import com.campus.campusmate.services.RealtimeService;

import timber.log.Timber;

/**
 * Single place that ends a session the server no longer honours.
 *
 * <p>Previously a failed token refresh only wiped the access/refresh tokens, leaving the cached
 * user id and role behind. The app then kept routing to the signed-in screens while every
 * request silently went out as the anon key, so RLS returned nothing and the profile fetch
 * surfaced "user_not_found" on every launch. Ending the session here keeps the two in sync:
 * either there is a user with a valid token, or there is no user at all.
 */
public final class SessionExpiry {

    /** Extra set on the {@link LoginActivity} intent so it can explain why the user is there. */
    public static final String EXTRA_SESSION_EXPIRED = "extra_session_expired";

    private SessionExpiry() {}

    /**
     * The token could not be refreshed: clear the whole session and send the user to log in.
     * Safe to call from any thread (it is called from OkHttp's authenticator).
     */
    public static synchronized void expire(Context context) {
        Context app = context.getApplicationContext();
        if (new SessionManager(app).getUserId() == null) return; // already signed out
        Timber.w("Session expired: refresh failed, signing out");
        end(app);
        Intent intent = new Intent(app, LoginActivity.class)
                .putExtra(EXTRA_SESSION_EXPIRED, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        // If the app is in the background, Android blocks this launch; that is fine, because
        // the cleared session already routes the next launch to the welcome/login flow.
        new Handler(Looper.getMainLooper()).post(() -> {
            try {
                app.startActivity(intent);
            } catch (RuntimeException e) {
                Timber.w(e, "Could not open login after session expiry");
            }
        });
    }

    /**
     * The user's profile row no longer exists (account deleted by an admin): clear the session
     * and return to the welcome screen with an explanation.
     */
    public static synchronized void profileMissing(Context context) {
        Context app = context.getApplicationContext();
        if (new SessionManager(app).getUserId() == null) return; // already signed out
        Timber.w("Signed-in user's profile row is missing, signing out");
        end(app);
        new Handler(Looper.getMainLooper()).post(() -> {
            Toast.makeText(app, "Your account could not be found. Please log in or register again.",
                    Toast.LENGTH_LONG).show();
            Intent intent = new Intent(app, WelcomeActivity.class)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
            app.startActivity(intent);
        });
    }

    private static void end(Context app) {
        RealtimeService.stop(app);
        new SessionManager(app).clearSession();
        LiveUpdates.restart();
    }
}

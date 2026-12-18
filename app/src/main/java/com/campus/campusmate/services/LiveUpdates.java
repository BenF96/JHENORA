package com.campus.campusmate.services;

import android.app.Application;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.lifecycle.DefaultLifecycleObserver;
import androidx.lifecycle.LifecycleOwner;
import androidx.lifecycle.LiveData;
import androidx.lifecycle.MutableLiveData;
import androidx.lifecycle.ProcessLifecycleOwner;

import com.campus.campusmate.utils.Constants;
import com.campus.campusmate.utils.SessionManager;
import com.campus.campusmate.utils.SupabaseManager;
import com.google.gson.JsonArray;
import com.google.gson.JsonElement;
import com.google.gson.JsonObject;
import com.google.gson.JsonParser;

import java.util.Collections;
import java.util.HashMap;
import java.util.Map;

import okhttp3.Request;
import okhttp3.Response;
import okhttp3.WebSocket;
import okhttp3.WebSocketListener;
import timber.log.Timber;

/**
 * Keeps the app's screens live: while the app is in the foreground, holds a Supabase
 * Realtime connection that listens for inserts, updates and deletes on the tables the
 * screens show, and bumps a per-table version so observing screens reload themselves
 * (see {@link #observe}). Realtime applies RLS with the signed-in user's token, so each
 * person only hears about rows they can read.
 * <p>
 * Separate from {@link RealtimeService} (always-on, background approval notifications):
 * this connection exists only while the app is visible, so it costs nothing in the
 * background.
 */
public final class LiveUpdates {

    public static final String TABLE_ANNOUNCEMENTS = Constants.DB_ANNOUNCEMENTS;
    public static final String TABLE_EVENTS = Constants.DB_EVENTS;
    public static final String TABLE_USERS = "users";
    public static final String TABLE_USER_ACTIVITY = "user_activity";
    public static final String TABLE_POST_VIEWS = "post_views";

    /** Waits for a burst of changes (e.g. bulk approvals) to settle before screens reload. */
    private static final long RELOAD_DEBOUNCE_MS = 800;
    private static final long HEARTBEAT_INTERVAL_MS = 25_000L;
    private static final long RECONNECT_BASE_DELAY_MS = 2_000L;
    private static final long RECONNECT_MAX_DELAY_MS = 30_000L;
    private static final String TOPIC = "realtime:jhenora-live";

    private static LiveUpdates instance;

    private final Application app;
    private final SessionManager session;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable heartbeat = this::sendHeartbeat;
    private final Runnable reconnect = this::connect;
    /** table -> how many changes seen; screens compare against what they last loaded. */
    private final MutableLiveData<Map<String, Long>> versions =
            new MutableLiveData<>(Collections.emptyMap());

    @Nullable private WebSocket socket;
    @Nullable private String joinedToken;
    private boolean foreground = false;
    private int reconnectAttempt = 0;
    private int ref = 1;

    private LiveUpdates(Application app) {
        this.app = app;
        this.session = new SessionManager(app);
    }

    /** Starts following the app's foreground state. Call once from Application.onCreate. */
    public static synchronized void init(Application app) {
        if (instance != null) return;
        instance = new LiveUpdates(app);
        ProcessLifecycleOwner.get().getLifecycle().addObserver(new DefaultLifecycleObserver() {
            @Override
            public void onStart(@NonNull LifecycleOwner owner) {
                instance.foreground = true;
                instance.connect();
            }

            @Override
            public void onStop(@NonNull LifecycleOwner owner) {
                instance.foreground = false;
                instance.disconnect();
            }
        });
    }

    @Nullable
    public static LiveUpdates get() {
        return instance;
    }

    /** Reconnects with the current session (call after login/logout, role changes). */
    public static void restart() {
        if (instance == null) return;
        instance.handler.post(() -> {
            instance.disconnect();
            if (instance.foreground) instance.connect();
        });
    }

    /**
     * Calls {@code onChange} (debounced, on the main thread) whenever any of {@code tables}
     * changes while {@code owner} is started, and once when it starts again if something
     * changed while it was stopped, so a screen never shows stale data.
     */
    public static void observe(@NonNull LifecycleOwner owner, @NonNull Runnable onChange,
                               @NonNull String... tables) {
        if (instance == null) return;
        Handler h = instance.handler;
        Map<String, Long> seen = new HashMap<>(snapshot(instance.versions.getValue(), tables));
        Runnable fire = onChange::run;
        instance.versions.observe(owner, all -> {
            boolean changed = false;
            for (String t : tables) {
                long v = all != null && all.containsKey(t) ? all.get(t) : 0L;
                Long before = seen.get(t);
                if (before == null || v != before) {
                    seen.put(t, v);
                    if (before != null) changed = true;
                }
            }
            if (changed) {
                h.removeCallbacks(fire);
                h.postDelayed(fire, RELOAD_DEBOUNCE_MS);
            }
        });
    }

    /** Current versions of {@code tables}, so changes from before a screen existed don't count. */
    private static Map<String, Long> snapshot(@Nullable Map<String, Long> all, String... tables) {
        Map<String, Long> m = new HashMap<>();
        for (String t : tables) m.put(t, all != null && all.containsKey(t) ? all.get(t) : 0L);
        return m;
    }

    /** Exposed for tests/diagnostics. */
    public LiveData<Map<String, Long>> versions() {
        return versions;
    }

    // --- Connection ---

    private void connect() {
        handler.removeCallbacks(reconnect);
        if (socket != null || !foreground || !session.isLoggedIn()) return;

        String url = Constants.SUPABASE_URL.replaceFirst("^http", "ws")
                + "/realtime/v1/websocket?apikey=" + Constants.SUPABASE_ANON_KEY + "&vsn=1.0.0";
        Request request = new Request.Builder().url(url).build();
        socket = SupabaseManager.getInstance(app).getHttpClient().newWebSocket(request, new WebSocketListener() {
            @Override
            public void onOpen(@NonNull WebSocket ws, @NonNull Response response) {
                handler.post(() -> {
                    reconnectAttempt = 0;
                    join(ws);
                    handler.removeCallbacks(heartbeat);
                    handler.postDelayed(heartbeat, HEARTBEAT_INTERVAL_MS);
                });
            }

            @Override
            public void onMessage(@NonNull WebSocket ws, @NonNull String text) {
                handleMessage(text);
            }

            @Override
            public void onFailure(@NonNull WebSocket ws, @NonNull Throwable t, @Nullable Response response) {
                Timber.w(t, "Live updates socket failure");
                handler.post(() -> onSocketGone(ws));
            }

            @Override
            public void onClosed(@NonNull WebSocket ws, int code, @NonNull String reason) {
                handler.post(() -> onSocketGone(ws));
            }
        });
    }

    private void disconnect() {
        handler.removeCallbacks(heartbeat);
        handler.removeCallbacks(reconnect);
        WebSocket ws = socket;
        socket = null;
        joinedToken = null;
        if (ws != null) ws.close(1000, "app in background");
    }

    private void onSocketGone(WebSocket ws) {
        if (ws != socket) return; // an old socket closing after a restart
        socket = null;
        joinedToken = null;
        handler.removeCallbacks(heartbeat);
        if (!foreground || !session.isLoggedIn()) return;
        reconnectAttempt++;
        long delay = Math.min(RECONNECT_BASE_DELAY_MS * (1L << Math.min(reconnectAttempt, 4)),
                RECONNECT_MAX_DELAY_MS);
        handler.postDelayed(reconnect, delay);
    }

    /** Subscribes to every table this user's screens show; admins also get admin-only tables. */
    private void join(WebSocket ws) {
        JsonArray changes = new JsonArray();
        changes.add(subscription(TABLE_ANNOUNCEMENTS));
        changes.add(subscription(TABLE_EVENTS));
        if (session.isAdmin()) {
            changes.add(subscription(TABLE_USERS));
            changes.add(subscription(TABLE_USER_ACTIVITY));
            changes.add(subscription(TABLE_POST_VIEWS));
        }
        JsonObject config = new JsonObject();
        config.add("postgres_changes", changes);

        JsonObject payload = new JsonObject();
        payload.add("config", config);
        String token = session.getAccessToken();
        if (token != null) payload.addProperty("access_token", token);
        joinedToken = token;

        ws.send(message(TOPIC, "phx_join", payload));
    }

    private static JsonObject subscription(String table) {
        JsonObject s = new JsonObject();
        s.addProperty("event", "*");
        s.addProperty("schema", "public");
        s.addProperty("table", table);
        return s;
    }

    /** Heartbeat; also hands Realtime the new token after a refresh so RLS keeps working. */
    private void sendHeartbeat() {
        WebSocket ws = socket;
        if (ws == null) return;
        String token = session.getAccessToken();
        if (token != null && !token.equals(joinedToken)) {
            JsonObject p = new JsonObject();
            p.addProperty("access_token", token);
            ws.send(message(TOPIC, "access_token", p));
            joinedToken = token;
        }
        ws.send(message("phoenix", "heartbeat", new JsonObject()));
        handler.postDelayed(heartbeat, HEARTBEAT_INTERVAL_MS);
    }

    private String message(String topic, String event, JsonObject payload) {
        JsonObject m = new JsonObject();
        m.addProperty("topic", topic);
        m.addProperty("event", event);
        m.add("payload", payload);
        m.addProperty("ref", String.valueOf(ref++));
        return m.toString();
    }

    private void handleMessage(String text) {
        try {
            JsonObject root = JsonParser.parseString(text).getAsJsonObject();
            JsonElement event = root.get("event");
            if (event != null && "phx_reply".equals(event.getAsString())
                    && TOPIC.equals(root.get("topic").getAsString())) {
                JsonObject reply = root.getAsJsonObject("payload");
                String status = reply != null && reply.has("status") ? reply.get("status").getAsString() : "?";
                if ("ok".equals(status)) Timber.d("Live updates: subscribed");
                else Timber.w("Live updates: subscription refused: %s", reply);
                return;
            }
            if (event != null && "system".equals(event.getAsString())) {
                JsonObject p = root.getAsJsonObject("payload");
                if (p != null && p.has("status") && !"ok".equals(p.get("status").getAsString())) {
                    Timber.w("Live updates: server reported %s", p);
                }
                return;
            }
            if (event == null || !"postgres_changes".equals(event.getAsString())) return;
            JsonObject payload = root.getAsJsonObject("payload");
            JsonObject data = payload != null ? payload.getAsJsonObject("data") : null;
            if (data == null || !data.has("table")) return;
            String table = data.get("table").getAsString();
            handler.post(() -> bump(table));
        } catch (RuntimeException e) {
            Timber.w(e, "Unreadable live update");
        }
    }

    private void bump(String table) {
        Map<String, Long> next = new HashMap<>(versions.getValue() != null ? versions.getValue() : Collections.emptyMap());
        Long v = next.get(table);
        next.put(table, v == null ? 1L : v + 1);
        versions.setValue(next);
    }
}

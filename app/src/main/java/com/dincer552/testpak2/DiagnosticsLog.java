package com.dincer552.testpak2;

import android.content.Context;
import android.os.Build;
import android.util.Log;
import org.json.JSONArray;
import org.json.JSONObject;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

public final class DiagnosticsLog {
    private static final String PREFS = "sunny_sip_diagnostics";
    private static final String KEY_EVENTS = "events";
    private static final int MAX_EVENTS = 400;

    private DiagnosticsLog() {}

    public static synchronized void record(Context context, String event, String message, Throwable error) {
        String safeMessage = redact(message == null ? "" : message);
        JSONObject item = new JSONObject();
        try {
            item.put("timestamp", new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSSZ", Locale.US).format(new Date()));
            item.put("level", error == null ? "INFO" : "ERROR");
            item.put("event", event == null ? "event" : event);
            item.put("message", safeMessage);
            if (error != null) {
                item.put("exception", error.getClass().getName());
                item.put("stackTrace", redact(Log.getStackTraceString(error)).substring(0, Math.min(8000, redact(Log.getStackTraceString(error)).length())));
            }
        } catch (Exception ignored) {}

        try {
            android.content.SharedPreferences prefs = context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
            JSONArray old = new JSONArray(prefs.getString(KEY_EVENTS, "[]"));
            JSONArray next = new JSONArray();
            int start = Math.max(0, old.length() - MAX_EVENTS + 1);
            for (int i = start; i < old.length(); i++) next.put(old.getJSONObject(i));
            next.put(item);
            prefs.edit().putString(KEY_EVENTS, next.toString()).apply();
        } catch (Exception e) {
            Log.e("SunnySipDiagnostics", "Log kaydedilemedi", e);
        }
        if (error != null) Log.e("SunnySipDiagnostics", event + ": " + safeMessage, error);
        else Log.i("SunnySipDiagnostics", event + ": " + safeMessage);
    }

    public static void install(Context context) {
        final Context app = context.getApplicationContext();
        final Thread.UncaughtExceptionHandler previous = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
            record(app, "FATAL_UNCAUGHT_EXCEPTION", "thread=" + thread.getName(), error);
            if (previous != null) previous.uncaughtException(thread, error);
        });
    }

    public static synchronized String exportJson(Context context) {
        try {
            android.content.pm.PackageInfo info = context.getPackageManager().getPackageInfo(context.getPackageName(), 0);
            long versionCode = Build.VERSION.SDK_INT >= 28 ? info.getLongVersionCode() : info.versionCode;
            JSONArray events = new JSONArray(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY_EVENTS, "[]"));
            JSONObject root = new JSONObject();
            root.put("schema", "sunny-sip-diagnostics-v1");
            root.put("app_id", "fasterfast");
            root.put("package_name", context.getPackageName());
            root.put("version_name", info.versionName == null ? "unknown" : info.versionName);
            root.put("version_code", versionCode);
            root.put("android_version", Build.VERSION.RELEASE);
            root.put("device", new JSONObject().put("manufacturer", Build.MANUFACTURER).put("model", Build.MODEL));
            root.put("events", events);
            return root.toString(2);
        } catch (Exception error) {
            return "{\"app_id\":\"fasterfast\",\"log_text\":\"Diagnostics export failed: " + redact(error.toString()) + "\"}";
        }
    }

    private static String redact(String value) {
        return value.replaceAll("(?i)(password|passwd|token|authorization|secret)(\\\\s*[=:]\\\\s*)[^\\\\s,;]+", "$1$2<redacted>")
            .replaceAll("(?i)Bearer\\\\s+[A-Za-z0-9._~+/=-]+", "Bearer <redacted>");
    }
}

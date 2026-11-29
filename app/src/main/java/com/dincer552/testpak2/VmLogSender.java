package com.dincer552.testpak2;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;
import org.json.JSONObject;
import java.net.HttpURLConnection;
import java.net.URL;

public final class VmLogSender {
    public interface Callback { void complete(String message, boolean success); }
    private static final String ENDPOINT = "https://signer.dinceryuksek.com/v1/diagnostics/logs";
    private VmLogSender() {}

    public static void send(Context context, String logText, Callback callback) {
        Context app = context.getApplicationContext();
        Handler main = new Handler(Looper.getMainLooper());
        Thread worker = new Thread(() -> {
            boolean success = false;
            String message;
            HttpURLConnection connection = null;
            try {
                JSONObject payload = new JSONObject(DiagnosticsLog.exportJson(app));
                payload.put("source", "game_diagnostics_button");
                payload.put("log_text", logText == null ? "" : logText.substring(Math.max(0, logText.length() - 430000)));
                byte[] body = payload.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8);
                connection = (HttpURLConnection) new URL(ENDPOINT).openConnection();
                connection.setRequestMethod("POST");
                connection.setConnectTimeout(15000);
                connection.setReadTimeout(30000);
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                connection.setRequestProperty("Accept", "application/json");
                connection.setRequestProperty("X-Diagnostics-App", "fasterfast");
                connection.setFixedLengthStreamingMode(body.length);
                try (java.io.OutputStream output = connection.getOutputStream()) { output.write(body); }
                int status = connection.getResponseCode();
                java.io.InputStream input = status >= 200 && status < 300 ? connection.getInputStream() : connection.getErrorStream();
                String response = "";
                if (input != null) {
                    try (java.io.BufferedReader reader = new java.io.BufferedReader(new java.io.InputStreamReader(input, java.nio.charset.StandardCharsets.UTF_8))) {
                        StringBuilder responseBuilder = new StringBuilder();
                        String line;
                        while ((line = reader.readLine()) != null) responseBuilder.append(line);
                        response = responseBuilder.toString();
                    }
                }
                if (status < 200 || status >= 300) throw new IllegalStateException("VM HTTP " + status + ": " + response);
                int count = new JSONObject(response).optInt("accepted_events", 0);
                success = true;
                message = "VM'ye " + count + " olay gönderildi.";
            } catch (Exception error) {
                message = "Log gönderilemedi: " + error.getMessage();
            } finally {
                if (connection != null) connection.disconnect();
            }
            final boolean ok = success;
            final String result = message;
            main.post(() -> callback.complete(result, ok));
        }, "sunny-sip-vm-log-upload");
        worker.setDaemon(true);
        worker.start();
    }
}

package dev.echo.inspector.nativecapture;

import android.os.SystemClock;
import io.flutter.plugin.common.EventChannel;
import java.io.IOException;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import okhttp3.Interceptor;
import okhttp3.Request;
import okhttp3.Response;

/** Records metadata for an app-owned client's calls without reading its streams. */
public final class EchoOkHttpInterceptor implements Interceptor {
  @Override
  public Response intercept(Chain chain) throws IOException {
    Request request = chain.request();
    EventChannel.EventSink sink = EchoInspectorNativePlugin.listener();
    if (sink == null) return chain.proceed(request);
    String url = request.url().newBuilder()
        .username("").password("").query(null).fragment(null).build().toString();
    if (url.length() > 2048) return chain.proceed(request);

    String id = UUID.randomUUID().toString();
    String method = request.method();
    long started = SystemClock.elapsedRealtime();
    Map<String, Object> outgoing = event(id, method, "request");
    outgoing.put("url", url);
    if (request.body() == null) outgoing.put("bodyBytes", 0);
    withContentLength(outgoing, request.header("Content-Length"));
    EchoInspectorNativePlugin.emit(sink, outgoing);
    try {
      Response response = chain.proceed(request);
      Map<String, Object> incoming = event(id, method, "response");
      incoming.put("status", response.code());
      incoming.put("elapsedMs", SystemClock.elapsedRealtime() - started);
      withContentLength(incoming, response.header("Content-Length"));
      EchoInspectorNativePlugin.emit(sink, incoming);
      return response;
    } catch (IOException error) {
      Map<String, Object> failed = event(id, method,
          chain.call().isCanceled() ? "cancelled" : "error");
      failed.put("elapsedMs", SystemClock.elapsedRealtime() - started);
      EchoInspectorNativePlugin.emit(sink, failed);
      throw error;
    }
  }

  private static Map<String, Object> event(String id, String method, String phase) {
    Map<String, Object> values = new HashMap<>();
    values.put("id", id);
    values.put("client", "OkHttp");
    values.put("method", method);
    values.put("phase", phase);
    return values;
  }

  private static void withContentLength(Map<String, Object> values, String header) {
    if (header == null) return;
    try {
      long length = Long.parseLong(header);
      if (length >= 0) values.put("bodyBytes", length);
    } catch (NumberFormatException ignored) {
      // An invalid header must not affect the original call.
    }
  }
}

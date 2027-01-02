package dev.echo.inspector.nativecapture;

import android.os.SystemClock;
import io.flutter.plugin.common.EventChannel;
import java.io.IOException;
import java.util.HashMap;
import java.util.Locale;
import java.util.Map;
import java.util.UUID;
import okhttp3.Headers;
import okhttp3.Interceptor;
import okhttp3.MediaType;
import okhttp3.Request;
import okhttp3.RequestBody;
import okhttp3.Response;
import okhttp3.ResponseBody;
import okio.Buffer;

/**
 * Records an app-owned client's calls.
 *
 * <p>Streams are left alone unless the app asked for bodies. Then text bodies are copied.
 */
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
    int limit = EchoInspectorNativePlugin.bodyLimit();
    if (limit > 0) {
      Map<String, String> sent = headers(request.headers());
      // OkHttp adds this header later, from the body.
      if (request.header("Content-Type") == null
          && request.body() != null
          && request.body().contentType() != null) {
        sent.put("Content-Type", request.body().contentType().toString());
      }
      outgoing.put("headers", sent);
      putBody(outgoing, requestBody(request, limit));
    }
    EchoInspectorNativePlugin.emit(sink, outgoing);
    try {
      Response response = chain.proceed(request);
      Map<String, Object> incoming = event(id, method, "response");
      incoming.put("status", response.code());
      incoming.put("elapsedMs", SystemClock.elapsedRealtime() - started);
      withContentLength(incoming, response.header("Content-Length"));
      if (limit > 0) {
        incoming.put("headers", headers(response.headers()));
        putBody(incoming, responseBody(response, limit));
      }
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

  private static Map<String, String> headers(Headers headers) {
    Map<String, String> values = new HashMap<>();
    for (String name : headers.names()) {
      values.put(name, String.join(", ", headers.values(name)));
    }
    return values;
  }

  private static void putBody(Map<String, Object> values, byte[] body) {
    if (body == null) return;
    values.put("body", body);
    values.put("bodyBytes", body.length);
  }

  /** Returns null when copying could change the upload or use too much memory. */
  private static byte[] requestBody(Request request, int limit) {
    RequestBody body = request.body();
    if (body == null || body.isDuplex() || body.isOneShot() || !isText(body.contentType())) {
      return null;
    }
    try {
      long length = body.contentLength();
      if (length <= 0 || length > limit) return null;
      Buffer copy = new Buffer();
      body.writeTo(copy);
      return copy.readByteArray();
    } catch (IOException | RuntimeException | OutOfMemoryError ignored) {
      // A body can be too big to copy. OkHttp reports any other problem when it sends it.
      return null;
    }
  }

  /** Peeks at a finished text response. The app still reads the original stream. */
  private static byte[] responseBody(Response response, int limit) {
    ResponseBody body = response.body();
    if (body == null
        || response.code() == 101
        || response.header("Content-Encoding") != null
        || body.contentLength() > limit
        || !isText(body.contentType())) {
      return null;
    }
    try {
      byte[] copy = response.peekBody(limit + 1L).bytes();
      return copy.length == 0 || copy.length > limit ? null : copy;
    } catch (IOException | RuntimeException | OutOfMemoryError ignored) {
      // A body can be too big to copy. The app sees any other problem when it reads it.
      return null;
    }
  }

  // An event stream or a gRPC call can stay open, and peeking would wait for it.
  private static boolean isText(MediaType type) {
    if (type == null) return false;
    String subtype = type.subtype().toLowerCase(Locale.ROOT);
    if (type.type().equals("text")) return !subtype.equals("event-stream");
    return subtype.equals("json")
        || subtype.endsWith("+json")
        || subtype.equals("xml")
        || subtype.endsWith("+xml")
        || subtype.equals("x-www-form-urlencoded");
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

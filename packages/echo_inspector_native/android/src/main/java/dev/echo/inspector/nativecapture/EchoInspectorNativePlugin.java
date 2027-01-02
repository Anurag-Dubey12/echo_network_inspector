package dev.echo.inspector.nativecapture;

import android.os.Handler;
import android.os.Looper;
import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.EventChannel;
import java.util.Map;

public final class EchoInspectorNativePlugin
    implements FlutterPlugin, EventChannel.StreamHandler {
  private static final Handler MAIN = new Handler(Looper.getMainLooper());
  private static volatile EventChannel.EventSink activeSink;
  private static volatile int activeBodyLimit;
  private EventChannel channel;
  private EventChannel.EventSink sink;

  @Override
  public void onAttachedToEngine(FlutterPluginBinding binding) {
    channel = new EventChannel(binding.getBinaryMessenger(), "dev.echo.inspector/native_traffic");
    channel.setStreamHandler(this);
  }

  @Override
  public void onDetachedFromEngine(FlutterPluginBinding binding) {
    channel.setStreamHandler(null);
    onCancel(null);
    channel = null;
  }

  @Override
  public void onListen(Object arguments, EventChannel.EventSink events) {
    sink = events;
    Object limit = arguments instanceof Map ? ((Map<?, ?>) arguments).get("maxBodyBytes") : null;
    activeBodyLimit = limit instanceof Number ? ((Number) limit).intValue() : 0;
    activeSink = events;
  }

  @Override
  public void onCancel(Object arguments) {
    if (activeSink == sink) activeSink = null;
    sink = null;
  }

  static EventChannel.EventSink listener() {
    return activeSink;
  }

  /** The largest body to copy, or 0 when the app did not ask for headers and bodies. */
  static int bodyLimit() {
    return activeBodyLimit;
  }

  static void emit(EventChannel.EventSink expectedSink, Map<String, Object> event) {
    MAIN.post(() -> {
      if (activeSink == expectedSink) expectedSink.success(event);
    });
  }
}

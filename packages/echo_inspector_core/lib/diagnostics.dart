/// Optional capture serialization and Dart VM Service integrations.
library;

export 'src/infrastructure/debug_extensions.dart'
    show attachEchoInspectorVmService, detachEchoInspectorVmService;
export 'src/infrastructure/flow_test_export.dart' show encodeEchoFlowTest;
export 'src/infrastructure/har_export.dart' show encodeEchoHar;
export 'src/infrastructure/postman_export.dart' show encodeEchoPostman;
export 'src/infrastructure/trace_export.dart' show encodeEchoTrace;
export 'src/infrastructure/trace_import.dart' show decodeEchoTrace;
export 'src/infrastructure/trace_limits.dart'
    show echoCaptureSizeError, maxEchoCaptureBytes;
export 'src/infrastructure/text_capture_report.dart'
    show buildEchoCurl, formatEchoCaptureReport;

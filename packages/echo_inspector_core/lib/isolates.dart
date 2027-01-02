/// Optional capture of calls made in background isolates.
library;

export 'src/infrastructure/isolates/isolate_capture_stub.dart'
    if (dart.library.io) 'src/infrastructure/isolates/isolate_capture_io.dart'
    show echoForIsolate, shareEchoWithIsolates;

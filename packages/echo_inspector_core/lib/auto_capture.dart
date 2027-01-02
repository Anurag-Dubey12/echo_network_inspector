/// Optional capture of every dart:io HTTP call in the app.
library;

export 'src/infrastructure/http/auto_capture_stub.dart'
    if (dart.library.io) 'src/infrastructure/http/auto_capture_io.dart'
    show attachEchoAutoCapture;

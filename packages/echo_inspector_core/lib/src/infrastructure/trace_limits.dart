import 'dart:convert';

/// Maximum size of a JSON snapshot supported by offline inspection.
const maxEchoCaptureBytes = 32 * 1024 * 1024;

const maxEchoCaptureEvents = 20000;

const echoCaptureSizeError = FormatException(
  'The capture exceeds the 32 MiB file limit. Choose a smaller capture.',
);

const echoCaptureEventLimitError = FormatException(
  'The capture exceeds the 20,000 event limit. Choose a smaller capture.',
);

void checkEchoCaptureSize(String snapshot) {
  if (snapshot.length > maxEchoCaptureBytes ||
      utf8.encode(snapshot).length > maxEchoCaptureBytes) {
    throw echoCaptureSizeError;
  }
}

import 'package:chumme/core/files/device_files.dart';

/// Answers [pick] with [result], or throws [error]. Counts calls in [calls].
class FakeVideoPicker extends VideoPickerDevice {
  FakeVideoPicker({this.result, this.error});

  PickedVideo? result;
  Object? error;
  int calls = 0;

  @override
  Future<PickedVideo?> pick() async {
    calls++;
    final failure = error;
    if (failure != null) throw failure;
    return result;
  }
}

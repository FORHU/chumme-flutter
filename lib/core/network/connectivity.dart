import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the internet is reachable, RN `hooks/useIsOnline.ts`. Only for
/// wording ("no internet" vs "reconnecting"); whether the socket is usable is
/// the socket's own state.
///
/// Having a network isn't enough: Wi-Fi without internet (a captive portal)
/// is offline here, as in RN.
final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final connectivity = Connectivity();
  bool hasNetwork(List<ConnectivityResult> r) => r.any((c) => c != ConnectivityResult.none);
  Stream<bool> network() async* {
    yield hasNetwork(await connectivity.checkConnectivity());
    yield* connectivity.onConnectivityChanged.map(hasNetwork);
  }

  yield* internetReachable(network(), probe: probeInternet);
});

/// The same check and timings as RN's NetInfo defaults.
final _probeUrl = Uri.parse('https://clients3.google.com/generate_204');
const _probeTimeout = Duration(seconds: 15);
const recheckReachable = Duration(seconds: 60);
const recheckUnreachable = Duration(seconds: 5);

/// Whether the internet answers: a captive portal answers the probe with its
/// login page or a redirect instead of 204.
Future<bool> probeInternet() async {
  final client = HttpClient()..connectionTimeout = _probeTimeout;
  try {
    final request = await client.headUrl(_probeUrl);
    request.followRedirects = false;
    final response = await request.close().timeout(_probeTimeout);
    await response.drain<void>();
    return response.statusCode == HttpStatus.noContent;
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

/// Turns [hasNetwork] into whether the internet is reachable. No network is
/// offline at once; a network is checked with [probe] whenever it changes,
/// then every [recheckReachable] while reachable and every
/// [recheckUnreachable] while not, so a portal login shows within seconds.
/// Until a probe answers, the last value stands.
Stream<bool> internetReachable(Stream<bool> hasNetwork, {required Future<bool> Function() probe}) {
  late final StreamController<bool> out;
  StreamSubscription<bool>? network;
  Timer? recheck;
  bool? last;
  // Bumped on every network change, so a probe it overtook is ignored.
  var generation = 0;

  void emit(bool reachable) {
    if (reachable != last) out.add(last = reachable);
  }

  void stop() {
    recheck?.cancel();
    generation++;
  }

  Future<void> check() async {
    stop();
    final id = generation;
    final reachable = await probe();
    if (id != generation) return;
    emit(reachable);
    recheck = Timer(reachable ? recheckReachable : recheckUnreachable, check);
  }

  out = StreamController<bool>(
    onListen: () {
      network = hasNetwork.listen((has) {
        if (has) {
          unawaited(check());
        } else {
          stop();
          emit(false);
        }
      }, onError: out.addError);
    },
    onCancel: () {
      stop();
      return network?.cancel();
    },
  );
  return out.stream;
}

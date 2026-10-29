import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../../../../ds/chumme_theme.dart';
import '../../../../ds/tokens.dart';
import '../../../../ds/widgets/widgets.dart';
import '../../data/circle_location.dart';
import '../../globe/country_centroids.dart';

/// Pans a map under a fixed pin to choose a Circle's exact spot, and pops
/// with it (RN `LocationPickerModal`). Opens on [initial], else the picked
/// country's centre, else the globe's default view.
Future<LngLat?> pickCircleLocation(BuildContext context, {LngLat? initial, String? country}) =>
    Navigator.of(context).push<LngLat>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _LocationPinScreen(
          start: initial ?? (country == null ? null : countryCentroid(country)),
        ),
      ),
    );

class _LocationPinScreen extends ConsumerStatefulWidget {
  const _LocationPinScreen({required this.start});

  final LngLat? start;

  @override
  ConsumerState<_LocationPinScreen> createState() => _LocationPinScreenState();
}

class _LocationPinScreenState extends ConsumerState<_LocationPinScreen> {
  late LngLat _center = widget.start ?? (lng: 122.0, lat: 12.0);
  late final _viewport = CameraViewportState(
    center: Point(coordinates: Position(_center.lng, _center.lat)),
    zoom: widget.start == null ? 1.6 : 4,
  );
  MapboxMap? _map;
  bool _locating = false;
  String? _locateError;

  void _onCamera(CameraChangedEventData event) {
    final c = event.cameraState.center.coordinates;
    setState(() => _center = (lng: c.lng.toDouble(), lat: c.lat.toDouble()));
  }

  Future<void> _useMyLocation() async {
    setState(() {
      _locating = true;
      _locateError = null;
    });
    final result = await ref.read(circleLocationProvider).locate();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _locateError = locateFailureText(result.failure);
    });
    final coords = result.coords;
    if (coords == null) return;
    await _map?.flyTo(
      CameraOptions(center: Point(coordinates: Position(coords.lng, coords.lat)), zoom: 10),
      MapAnimationOptions(duration: 900),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.chumme.colors;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Pin on map')),
      body: Stack(
        children: [
          MapWidget(
            styleUri: MapboxStyles.DARK,
            viewport: _viewport,
            onMapCreated: (map) => _map = map,
            onCameraChangeListener: _onCamera,
          ),
          // The pin stays put; the map moves under it. Its tip is the spot.
          IgnorePointer(
            child: Center(
              child: Transform.translate(
                offset: const Offset(0, -18),
                child: Icon(PhosphorIconsFill.mapPin, size: 40, color: c.brandPrimary),
              ),
            ),
          ),
          Positioned(
            left: ChummeSpace.s4,
            right: ChummeSpace.s4,
            // The Circles tab runs under the tab bar; its height is in the padding.
            bottom: MediaQuery.paddingOf(context).bottom + ChummeSpace.s5,
            child: Material(
              color: c.surfaceCard,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(ChummeSpace.s4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: ChummeSpace.s3,
                  children: [
                    Text(
                      '${_center.lat.toStringAsFixed(4)}, ${_center.lng.toStringAsFixed(4)}',
                      textAlign: TextAlign.center,
                      style: t.titleSmall,
                    ),
                    if (_locateError != null)
                      Text(
                        _locateError!,
                        textAlign: TextAlign.center,
                        style: t.bodySmall?.copyWith(color: c.textMuted),
                      ),
                    ChummeButton(
                      label: 'Use my location',
                      variant: ChummeButtonVariant.secondary,
                      loading: _locating,
                      onPressed: _locating ? null : _useMyLocation,
                    ),
                    ChummeButton(
                      label: 'Confirm location',
                      onPressed: () => Navigator.of(context).pop(_center),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// RN's wording for each way "Use my location" can fail; null for success.
String? locateFailureText(LocateFailure? failure) => switch (failure) {
  null => null,
  LocateFailure.denied => 'Location permission denied — pin it on the map instead.',
  LocateFailure.unavailable => 'Location is unavailable — pin it on the map instead.',
  LocateFailure.failed => "Couldn't get a fix — pin it on the map instead.",
};

// lib/features/ar_experience/presentation/widgets/place_anchor_bottom_sheet.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:active/features/ar_experience/presentation/controllers/geospatial_provider.dart';

/// Bottom sheet that collects lat / lng / alt / heading and dispatches
/// a [placeAnchor] call to the [GeospatialNotifier].
class PlaceAnchorBottomSheet extends ConsumerStatefulWidget {
  const PlaceAnchorBottomSheet({super.key});

  @override
  ConsumerState<PlaceAnchorBottomSheet> createState() =>
      _PlaceAnchorBottomSheetState();
}

class _PlaceAnchorBottomSheetState
    extends ConsumerState<PlaceAnchorBottomSheet> {
  final _formKey   = GlobalKey<FormState>();
  final _latCtrl   = TextEditingController();
  final _lngCtrl   = TextEditingController();
  final _altCtrl   = TextEditingController(text: '0.0');
  final _headCtrl  = TextEditingController(text: '0.0');
  final _labelCtrl = TextEditingController();
  bool _loadingLocation = false;

  @override
  void initState() {
    super.initState();
    _fetchLocation();
  }

  @override
  void dispose() {
    for (final c in [_latCtrl, _lngCtrl, _altCtrl, _headCtrl, _labelCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchLocation() async {
    setState(() => _loadingLocation = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.best,
      ).timeout(const Duration(seconds: 10));
      if (!mounted) return;
      _latCtrl.text = pos.latitude.toStringAsFixed(7);
      _lngCtrl.text = pos.longitude.toStringAsFixed(7);
      _altCtrl.text = pos.altitude.toStringAsFixed(1);
    } catch (_) {
      // Leave fields empty so user can type manually
    } finally {
      if (mounted) setState(() => _loadingLocation = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        left: 20,
        right: 20,
        top: 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Place POI Marker',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: _loadingLocation
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 18),
                label: Text(
                  _loadingLocation ? 'Getting location…' : 'Use my location',
                ),
                onPressed: _loadingLocation ? null : _fetchLocation,
              ),
              const SizedBox(height: 12),
              _Field(ctrl: _latCtrl,  label: 'Latitude',   hint: 'e.g. 41.0082'),
              _Field(ctrl: _lngCtrl,  label: 'Longitude',  hint: 'e.g. 28.9784'),
              _Field(ctrl: _altCtrl,  label: 'Altitude (m above WGS-84)', hint: '0.0'),
              _Field(ctrl: _headCtrl, label: 'Heading (° CW from North)', hint: '0.0'),
              _Field(ctrl: _labelCtrl, label: 'Label', hint: 'Coffee Shop',
                  isNumeric: false),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon:  const Icon(Icons.add_location_alt),
                label: const Text('Place POI Marker'),
                onPressed: _submit,
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    ref.read(geospatialProvider.notifier).placeAnchor(
          latitude:  double.parse(_latCtrl.text),
          longitude: double.parse(_lngCtrl.text),
          altitude:  double.parse(_altCtrl.text),
          heading:   double.parse(_headCtrl.text),
          label:     _labelCtrl.text.isEmpty ? null : _labelCtrl.text,
        );
    Navigator.of(context).pop();
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.ctrl,
    required this.label,
    required this.hint,
    this.isNumeric = true,
  });
  final TextEditingController ctrl;
  final String label;
  final String hint;
  final bool isNumeric;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: ctrl,
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          keyboardType: isNumeric
              ? const TextInputType.numberWithOptions(
                  decimal: true, signed: true)
              : TextInputType.text,
          validator: (v) {
            if (v == null || v.isEmpty) return 'Required';
            if (isNumeric && double.tryParse(v) == null) {
              return 'Enter a valid number';
            }
            return null;
          },
        ),
      );
}

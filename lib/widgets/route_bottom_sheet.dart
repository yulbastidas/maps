import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

class RouteAlternative {
  final String tag; // safe / balanced / fast
  final double distanceKm;
  final double timeMin;
  final List<LatLng> polyline;

  RouteAlternative({
    required this.tag,
    required this.distanceKm,
    required this.timeMin,
    required this.polyline,
  });
}

typedef OnSelect = void Function(RouteAlternative alt);

class RouteBottomSheet extends StatelessWidget {
  final RouteAlternative selected;
  final List<RouteAlternative> others;
  final OnSelect onSelect;

  const RouteBottomSheet({
    super.key,
    required this.selected,
    required this.others,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final all = [selected, ...others];
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 4,
              width: 40,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const Text(
              "Rutas encontradas",
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            for (final r in all)
              ListTile(
                leading: Icon(
                  r.tag == 'safe'
                      ? Icons.shield
                      : r.tag == 'balanced'
                      ? Icons.balance
                      : Icons.bolt_outlined,
                ),
                title: Text(
                  "${r.tag.toUpperCase()} • ${r.timeMin.toStringAsFixed(0)} min",
                ),
                subtitle: Text("${r.distanceKm.toStringAsFixed(2)} km"),
                onTap: () => onSelect(r),
              ),
          ],
        ),
      ),
    );
  }
}

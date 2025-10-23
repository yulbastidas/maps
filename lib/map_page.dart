import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'services/supabase_service.dart';

const pastoCenter = LatLng(1.2136, -77.2811);

// Stadia Alidade Smooth (bonito y claro)
const tileUrl =
    'https://tiles.stadiamaps.com/tiles/alidade_smooth/{z}/{x}/{y}{r}.png';
const tileAttrib = '© Stadia Maps © OpenMapTiles © OpenStreetMap contributors';

class MapPage extends StatefulWidget {
  const MapPage({super.key});
  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  final mapController = MapController();

  LatLng? origin;
  LatLng? dest;

  // Ruta
  List<LatLng> polyline = [];
  String status = 'Toca el mapa para elegir destino';

  // Capas
  bool showLights = true;
  bool showReports = true;
  List<CircleMarker> lightCircles = [];
  List<Marker> reportMarkers = [];

  @override
  void initState() {
    super.initState();
    _setMyLocation();
    _loadLayers();
  }

  // Ubicación actual (con permisos)
  Future<void> _setMyLocation() async {
    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever ||
        perm == LocationPermission.denied) {
      setState(() => status = 'Permiso de ubicación denegado');
      return;
    }
    final pos = await Geolocator.getCurrentPosition();
    setState(() {
      origin = LatLng(pos.latitude, pos.longitude);
      status = 'Origen actualizado';
    });
    mapController.move(origin!, 15);
  }

  // Cargar luminarias + reportes
  Future<void> _loadLayers() async {
    try {
      final lights = await Sb.loadLights();
      final reports = await Sb.loadReportsNight();

      lightCircles = lights.map((l) {
        final lat = (l['lat'] as num).toDouble();
        final lon = (l['lon'] as num).toDouble();
        final apagada = (l['estado'] == 'apagada');

        // Glow simple (círculos)
        return CircleMarker(
          point: LatLng(lat, lon),
          radius: apagada ? 16 : 18,
          color: (apagada ? Colors.redAccent : Colors.amberAccent).withOpacity(
            apagada ? 0.45 : 0.35,
          ),
          borderStrokeWidth: 0,
        );
      }).toList();

      reportMarkers = reports.map((r) {
        final lat = (r['lat'] as num).toDouble();
        final lon = (r['lon'] as num).toDouble();
        final tipo = (r['tipo'] as String?) ?? 'otro';
        final color = (tipo == 'robo')
            ? Colors.red
            : (tipo == 'zona_oscura')
            ? Colors.orange
            : Colors.amber;
        return Marker(
          point: LatLng(lat, lon),
          width: 28,
          height: 28,
          child: Icon(Icons.report, color: color, size: 24),
        );
      }).toList();

      setState(() {});
    } catch (_) {
      /* silencioso */
    }
  }

  List<LatLng> _polyFromGeoJson(Map<String, dynamic> geom) {
    final coords = (geom['coordinates'] as List)
        .map<LatLng>(
          (c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
        )
        .toList();
    return coords;
  }

  Future<void> _getSafeRoute() async {
    if (origin == null || dest == null) return;
    setState(() => status = 'Calculando ruta segura…');
    try {
      final data = await Sb.getSafeRoutes(
        oLat: origin!.latitude,
        oLon: origin!.longitude,
        dLat: dest!.latitude,
        dLon: dest!.longitude,
        hour: DateTime.now().hour,
      );

      final best = data['best'] as Map<String, dynamic>;
      final geometry = best['geometry'] as Map<String, dynamic>;
      final coords = _polyFromGeoJson(geometry);

      setState(() {
        polyline = coords;
        status =
            "Ruta ${best['tag'] ?? 'fast'}: ${((best['distance_m'] as num) / 1000).toStringAsFixed(2)} km • ${(best['time_min'] as num).toStringAsFixed(0)} min";
      });
    } catch (e) {
      setState(() => status = 'Error: $e');
    }
  }

  Future<void> _reportHere() async {
    if (dest == null) return;
    final tipo = await showDialog<String>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Reportar incidente'),
        children: [
          for (final t in ['zona_oscura', 'acoso', 'robo', 'sospechoso'])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, t),
              child: Text(t.replaceAll('_', ' ').toUpperCase()),
            ),
        ],
      ),
    );
    if (tipo == null) return;
    await Sb.addNightReport(
      tipo: tipo,
      lat: dest!.latitude,
      lon: dest!.longitude,
      hora: DateTime.now().hour,
    );
    setState(() => status = 'Reporte enviado ✓');
    _loadLayers();
  }

  @override
  Widget build(BuildContext context) {
    final center = origin ?? pastoCenter;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ruta segura (noche)'),
        actions: [
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('Luminarias'),
            selected: showLights,
            onSelected: (v) => setState(() => showLights = v),
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('Reportes'),
            selected: showReports,
            onSelected: (v) => setState(() => showReports = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: mapController,
            options: MapOptions(
              initialCenter: center,
              initialZoom: 14,
              onTap: (tapPos, ll) => setState(() => dest = ll),
            ),
            children: [
              TileLayer(
                urlTemplate: tileUrl,
                // para OSM simple: 'https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png'
                // subdomains: const ['a','b','c'],
                userAgentPackageName: 'com.example.app',
              ),
              if (showLights && lightCircles.isNotEmpty)
                CircleLayer(circles: lightCircles),
              if (showReports && reportMarkers.isNotEmpty)
                MarkerLayer(markers: reportMarkers),
              if (origin != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: origin!,
                      width: 36,
                      height: 36,
                      child: const Icon(Icons.my_location, size: 30),
                    ),
                  ],
                ),
              if (dest != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: dest!,
                      width: 38,
                      height: 38,
                      child: const Icon(Icons.location_on, size: 34),
                    ),
                  ],
                ),
              if (polyline.isNotEmpty)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: polyline,
                      strokeWidth: 6,
                      color: Colors.greenAccent.shade400,
                    ),
                  ],
                ),
            ],
          ),

          // Panel info superior
          Positioned(
            left: 12,
            right: 12,
            top: 12,
            child: Card(
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(status),
              ),
            ),
          ),

          // Botonera derecha
          Positioned(
            right: 16,
            bottom: 24,
            child: Column(
              children: [
                _Fab(
                  label: 'Ir a Pasto',
                  icon: Icons.place,
                  onTap: () => mapController.move(pastoCenter, 14),
                ),
                const SizedBox(height: 10),
                _Fab(
                  label: 'Ubicarme',
                  icon: Icons.my_location,
                  onTap: _setMyLocation,
                ),
                const SizedBox(height: 10),
                _Fab(
                  label: 'Ruta segura',
                  icon: Icons.shield_moon,
                  onTap: (origin != null && dest != null)
                      ? _getSafeRoute
                      : null,
                ),
                const SizedBox(height: 10),
                _Fab(
                  label: 'Reportar aquí',
                  icon: Icons.report,
                  color: Colors.orange,
                  onTap: (dest != null) ? _reportHere : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Fab extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  const _Fab({required this.label, required this.icon, this.onTap, this.color});

  @override
  Widget build(BuildContext context) {
    return ElevatedButton.icon(
      onPressed: onTap,
      icon: Icon(icon),
      label: Text(label),
      style: ElevatedButton.styleFrom(
        backgroundColor: color ?? Colors.white,
        foregroundColor: color != null ? Colors.white : Colors.indigo,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

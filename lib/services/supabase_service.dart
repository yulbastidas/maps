import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

class Sb {
  static final _cli = Supabase.instance.client;

  /// Llama a la Edge Function 'bright-handler'. Si falla por CORS,
  /// usa OSRM directo como HOTFIX (sin score, pero pinta la ruta).
  static Future<Map<String, dynamic>> getSafeRoutes({
    required double oLat,
    required double oLon,
    required double dLat,
    required double dLon,
    required int hour,
  }) async {
    try {
      final res = await _cli.functions.invoke(
        'bright-handler',
        body: {
          'origin': [oLat, oLon],
          'dest': [dLat, dLon],
          'hour': hour,
        },
      );
      final data = (res.data ?? {}) as Map<String, dynamic>;
      if (data['best'] == null) throw Exception('sin rutas');
      await _logRouteRequest(
        source: 'edge',
        oLat: oLat,
        oLon: oLon,
        dLat: dLat,
        dLon: dLon,
        hour: hour,
        tag: (data['best']['tag'] ?? 'safe') as String?,
        distanceM: (data['best']['distance_m'] as num?)?.toDouble(),
        timeMin: (data['best']['time_min'] as num?)?.toDouble(),
      );
      return data;
    } catch (_) {
      final uri = Uri.parse(
        'https://router.project-osrm.org/route/v1/foot/$oLon,$oLat;$dLon,$dLat'
        '?alternatives=true&overview=full&geometries=geojson&steps=false',
      );
      final r = await http.get(uri);
      if (r.statusCode != 200) {
        throw Exception('OSRM error ${r.statusCode}');
      }
      final j = json.decode(r.body) as Map<String, dynamic>;
      final routes = (j['routes'] as List?) ?? [];
      if (routes.isEmpty) throw Exception('OSRM sin rutas');

      final best = routes.first as Map<String, dynamic>;
      final others = routes
          .skip(1)
          .take(2)
          .cast<Map<String, dynamic>>()
          .toList();

      final data = {
        'best': {
          'tag': 'fast',
          'distance_m': best['distance'],
          'time_min': (best['duration'] as num) / 60,
          'geometry': best['geometry'],
          'risk_reports': 0,
          'lights_bad': 0,
          'support_near': 0,
          'safety_score': null,
        },
        'others': others
            .map(
              (m) => {
                'tag': 'alt',
                'distance_m': m['distance'],
                'time_min': (m['duration'] as num) / 60,
                'geometry': m['geometry'],
              },
            )
            .toList(),
      };

      await _logRouteRequest(
        source: 'fallback',
        oLat: oLat,
        oLon: oLon,
        dLat: dLat,
        dLon: dLon,
        hour: hour,
        tag: 'fast',
        distanceM: (best['distance'] as num?)?.toDouble(),
        timeMin: ((best['duration'] as num?)?.toDouble() ?? 0) / 60,
      );
      return data;
    }
  }

  /// Insertar reporte nocturno
  static Future<void> addNightReport({
    required String tipo,
    required double lat,
    required double lon,
    required int hora,
    String? nota,
  }) async {
    await _cli.from('reports_night').insert({
      'tipo': tipo,
      'lat': lat,
      'lon': lon,
      'hora': hora,
      'nota': nota ?? '',
    });
  }

  /// (Opcional) Log de solicitudes de ruta
  static Future<void> _logRouteRequest({
    required String source,
    required double oLat,
    required double oLon,
    required double dLat,
    required double dLon,
    required int hour,
    String? tag,
    double? distanceM,
    double? timeMin,
  }) async {
    try {
      await _cli.from('route_requests').insert({
        'source': source,
        'o_lat': oLat,
        'o_lon': oLon,
        'd_lat': dLat,
        'd_lon': dLon,
        'hour': hour,
        'tag': tag,
        'distance_m': distanceM,
        'time_min': timeMin,
      });
    } catch (_) {
      /* silencioso */
    }
  }

  /// Cargar luminarias
  static Future<List<Map<String, dynamic>>> loadLights() async {
    final data = await _cli
        .from('lights')
        .select('lat, lon, estado')
        .limit(1000);
    return (data as List).cast<Map<String, dynamic>>();
  }

  /// Cargar reportes
  static Future<List<Map<String, dynamic>>> loadReportsNight() async {
    final data = await _cli
        .from('reports_night')
        .select('lat, lon, tipo, hora')
        .limit(1000);
    return (data as List).cast<Map<String, dynamic>>();
  }
}

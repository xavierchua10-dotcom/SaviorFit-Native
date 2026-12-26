import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'widgets.dart';

/// A spot counts as "at the gym" within this many metres.
const double kGymRadius = 100;

/// Google Maps is used when the build has a key; without one the free map stays.
const String _mapsKey = String.fromEnvironment('MAPS_API_KEY');
const String _androidPkg = String.fromEnvironment('ANDROID_PKG');
const String _androidCert = String.fromEnvironment('ANDROID_CERT');
const bool _google = _mapsKey != '';

class Gym {
  Gym({required this.name, required this.lat, required this.lng});
  final String name;
  final double lat;
  final double lng;

  Map<String, dynamic> toJson() => {'name': name, 'lat': lat, 'lng': lng};

  static Gym? fromJson(dynamic j) {
    if (j is! Map) return null;
    final lat = j['lat'];
    final lng = j['lng'];
    if (lat is! num || lng is! num) return null;
    final n = j['name'];
    return Gym(name: n is String && n.trim().isNotEmpty ? n : 'My gym', lat: lat.toDouble(), lng: lng.toDouble());
  }
}

/// Saved gyms live on the phone only.
class GymStore {
  static const _key = 'sf_gyms_v1';
  static final ValueNotifier<List<Gym>> list = ValueNotifier<List<Gym>>(<Gym>[]);
  static bool _loaded = false;

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final j = jsonDecode(raw);
      if (j is List) {
        list.value = [for (final x in j) if (Gym.fromJson(x) != null) Gym.fromJson(x)!];
      }
    } catch (_) {}
  }

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode([for (final g in list.value) g.toJson()]));
    } catch (_) {}
  }

  static Future<void> add(Gym g) async {
    list.value = [...list.value, g];
    await _save();
  }

  static Future<void> removeAt(int i) async {
    final l = [...list.value];
    if (i < 0 || i >= l.length) return;
    l.removeAt(i);
    list.value = l;
    await _save();
  }
}

class GymLoc {
  /// True when we may read the location. With [ask] it shows the phone's permission box.
  static Future<bool> ensure({bool ask = false}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied && ask) p = await Geolocator.requestPermission();
      return p == LocationPermission.always || p == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  static Future<Position?> now() async {
    try {
      return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 8)));
    } catch (_) {
      try {
        return await Geolocator.getLastKnownPosition();
      } catch (_) {
        return null;
      }
    }
  }
}

/// "My gyms" list, opened from Profile.
class GymsScreen extends StatefulWidget {
  GymsScreen({super.key});
  @override
  State<GymsScreen> createState() => _GymsScreenState();
}

class _GymsScreenState extends State<GymsScreen> {
  @override
  void initState() {
    super.initState();
    GymStore.load();
  }

  Future<void> _add() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => GymMapScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: IconThemeData(color: txt),
        title: Text('My gyms', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
      ),
      body: ValueListenableBuilder<List<Gym>>(
        valueListenable: GymStore.list,
        builder: (context, gyms, _) {
          return ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, 40), children: [
            Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: Text('Save your gym. When you open SaviorFit there, it asks if you want to start. Saved gyms stay on your phone. Map search and finding nearby gyms use ${_google ? 'Google Maps' : 'OpenStreetMap'}.', style: TextStyle(fontSize: 14, height: 1.4, color: dim)),
            ),
            for (var i = 0; i < gyms.length; i++)
              Container(
                margin: EdgeInsets.only(bottom: 10),
                padding: EdgeInsets.fromLTRB(14, 10, 6, 10),
                decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                child: Row(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: gold.withOpacity(.16), shape: BoxShape.circle),
                    child: Icon(Icons.place_outlined, color: gold, size: 22),
                  ),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(gyms[i].name, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: txt)),
                      Text('Counts as here within ${kGymRadius.round()} m', style: TextStyle(fontSize: 13, color: dim)),
                    ]),
                  ),
                  IconButton(
                    tooltip: 'Remove gym',
                    icon: Icon(Icons.delete_outline, color: dim),
                    onPressed: () => GymStore.removeAt(i),
                  ),
                ]),
              ),
            PressFx(
              child: GestureDetector(
                onTap: _add,
                child: Container(
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withOpacity(.6))),
                  child: Text('+ ADD GYM ON MAP', style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 1.5, color: gold)),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}

class _Hit {
  _Hit(this.title, this.point, [this.address = '']);
  final String title;
  final LatLng point;
  final String address;
}

class _Busy implements Exception {}

/// Pick the gym on a map: tap to move the pin, search by name, or use your location.
class GymMapScreen extends StatefulWidget {
  GymMapScreen({super.key});
  @override
  State<GymMapScreen> createState() => _GymMapScreenState();
}

class _GymMapScreenState extends State<GymMapScreen> {
  final MapController _mc = MapController();
  gm.GoogleMapController? _gc;
  final TextEditingController _name = TextEditingController(text: 'My gym');
  final TextEditingController _q = TextEditingController();
  LatLng _pin = LatLng(3.1390, 101.6869);
  List<_Hit> _hits = [];
  List<_Hit> _near = [];
  bool _finding = false;
  bool _searching = false;
  String _msg = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _name.dispose();
    _q.dispose();
    _mc.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (await GymLoc.ensure()) {
      final p = await GymLoc.now();
      if (p != null && mounted) _go(LatLng(p.latitude, p.longitude));
    }
  }

  void _go(LatLng p, {double zoom = 17}) {
    setState(() => _pin = p);
    try {
      if (_google) {
        _gc?.moveCamera(gm.CameraUpdate.newLatLngZoom(_g(p), zoom));
      } else {
        _mc.move(p, zoom);
      }
    } catch (_) {}
  }

  gm.LatLng _g(LatLng p) => gm.LatLng(p.latitude, p.longitude);

  Map<String, dynamic> _circle(LatLng p, double radius) => {
        'circle': {
          'center': {'latitude': p.latitude, 'longitude': p.longitude},
          'radius': radius
        }
      };

  /// Asks Google Places. Throws _Busy when the daily limit is used up.
  Future<List<_Hit>> _places(String method, Map<String, dynamic> body) async {
    final c = HttpClient()..connectionTimeout = Duration(seconds: 8);
    try {
      final req = await c.postUrl(Uri.https('places.googleapis.com', '/v1/places:$method'));
      req.headers.set('Content-Type', 'application/json; charset=utf-8');
      req.headers.set('X-Goog-Api-Key', _mapsKey);
      req.headers.set('X-Goog-FieldMask', 'places.displayName,places.formattedAddress,places.location');
      req.headers.set('X-Android-Package', _androidPkg);
      req.headers.set('X-Android-Cert', _androidCert);
      req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close().timeout(Duration(seconds: 15));
      final text = await res.transform(utf8.decoder).join();
      if (res.statusCode == 429) throw _Busy();
      if (res.statusCode != 200) throw HttpException('Places ${res.statusCode}');
      final j = jsonDecode(text);
      final out = <_Hit>[];
      final list = j is Map ? j['places'] : null;
      if (list is List) {
        for (final x in list) {
          if (x is! Map) continue;
          final name = x['displayName'] is Map ? x['displayName']['text'] : null;
          final at = x['location'];
          if (name == null || at is! Map) continue;
          final la = at['latitude'];
          final lo = at['longitude'];
          if (la is! num || lo is! num) continue;
          out.add(_Hit('$name', LatLng(la.toDouble(), lo.toDouble()), '${x['formattedAddress'] ?? ''}'));
        }
      }
      return out;
    } finally {
      c.close();
    }
  }

  Future<void> _mine() async {
    setState(() => _msg = '');
    if (!await GymLoc.ensure(ask: true)) {
      if (mounted) setState(() => _msg = 'Location is off. Turn it on in your phone settings.');
      return;
    }
    final p = await GymLoc.now();
    if (!mounted) return;
    if (p == null) {
      setState(() => _msg = 'Could not find you. Try again outside.');
      return;
    }
    _go(LatLng(p.latitude, p.longitude));
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = true;
      _msg = '';
      _hits = [];
    });
    final found = <_Hit>[];
    try {
      if (_google) {
        found.addAll(await _places('searchText', {'textQuery': q, 'maxResultCount': 5, 'locationBias': _circle(_pin, 30000)}));
      } else {
        final c = HttpClient()..connectionTimeout = Duration(seconds: 8);
        final req = await c.getUrl(Uri.https('nominatim.openstreetmap.org', '/search', {'q': q, 'format': 'jsonv2', 'limit': '5'}));
        req.headers.set('User-Agent', 'SaviorFit/1.0 (gym picker)');
        final res = await req.close().timeout(Duration(seconds: 10));
        final body = await res.transform(utf8.decoder).join();
        c.close();
        final j = jsonDecode(body);
        if (j is List) {
          for (final x in j) {
            if (x is! Map) continue;
            final la = double.tryParse('${x['lat']}');
            final lo = double.tryParse('${x['lon']}');
            if (la == null || lo == null) continue;
            found.add(_Hit('${x['display_name'] ?? q}', LatLng(la, lo)));
          }
        }
      }
    } on _Busy {
      if (mounted) setState(() => _msg = 'Search is busy today. Tap the map instead.');
    } catch (_) {
      if (mounted) setState(() => _msg = 'Search needs internet. You can still tap the map.');
    }
    if (!mounted) return;
    setState(() {
      _searching = false;
      _hits = found;
      if (found.isEmpty && _msg.isEmpty) _msg = 'No place found. Try another name.';
    });
  }

  Future<void> _findNear() async {
    if (_finding) return;
    setState(() {
      _finding = true;
      _msg = '';
      _hits = [];
    });
    if (await GymLoc.ensure(ask: true)) {
      final p = await GymLoc.now();
      if (p != null && mounted) _go(LatLng(p.latitude, p.longitude), zoom: 15);
    }
    final c0 = _pin;
    final found = <_Hit>[];
    var failed = false;
    var busy = false;
    try {
      if (_google) {
        found.addAll(await _places('searchNearby', {
          'includedTypes': ['gym', 'fitness_center'],
          'maxResultCount': 20,
          'locationRestriction': _circle(c0, 3000),
        }));
      } else {
      final a = 'around:3000,${c0.latitude},${c0.longitude}';
      final q = '[out:json][timeout:15];(nwr["leisure"="fitness_centre"]($a);nwr["amenity"="gym"]($a);nwr["leisure"="sports_centre"]["sport"~"fitness|gym"]($a););out center 40;';
      final c = HttpClient()..connectionTimeout = Duration(seconds: 8);
      final req = await c.getUrl(Uri.https('overpass-api.de', '/api/interpreter', {'data': q}));
      req.headers.set('User-Agent', 'SaviorFit/1.0 (gym picker)');
      final res = await req.close().timeout(Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join();
      c.close();
      final j = jsonDecode(body);
      final els = j is Map ? j['elements'] : null;
      if (els is List) {
        for (final x in els) {
          if (x is! Map) continue;
          final tags = x['tags'];
          final name = tags is Map ? tags['name'] : null;
          if (name == null || '$name'.trim().isEmpty) continue;
          final ctr = x['center'];
          final la = double.tryParse('${x['lat'] ?? (ctr is Map ? ctr['lat'] : null)}');
          final lo = double.tryParse('${x['lon'] ?? (ctr is Map ? ctr['lon'] : null)}');
          if (la == null || lo == null) continue;
          if (found.any((h) => h.title == '$name')) continue;
          found.add(_Hit('$name', LatLng(la, lo)));
        }
      }
      }
    } on _Busy {
      busy = true;
    } catch (_) {
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _finding = false;
      _near = found;
      if (busy) {
        _msg = 'Search is busy today. Tap the map instead.';
      } else if (failed) {
        _msg = 'Could not load gyms. Check your internet.';
      } else if (found.isEmpty) {
        _msg = 'No gyms found near here. Search by name or tap the map.';
      } else {
        _msg = 'Tap a gym pin to pick it.';
      }
    });
  }

  Future<void> _save() async {
    final n = _name.text.trim();
    await GymStore.add(Gym(name: n.isEmpty ? 'My gym' : n, lat: _pin.latitude, lng: _pin.longitude));
    await GymLoc.ensure(ask: true);
    if (mounted) Navigator.of(context).pop();
  }

  void _pick(LatLng p) => setState(() {
        _pin = p;
        _hits = [];
      });

  Widget _googleMap() {
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(target: _g(_pin), zoom: 15),
      onMapCreated: (c) {
        _gc = c;
        c.moveCamera(gm.CameraUpdate.newLatLng(_g(_pin)));
      },
      onTap: (p) => _pick(LatLng(p.latitude, p.longitude)),
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      circles: {
        gm.Circle(circleId: gm.CircleId('here'), center: _g(_pin), radius: kGymRadius, fillColor: gold.withOpacity(.2), strokeColor: gold, strokeWidth: 2),
      },
      markers: {
        for (var i = 0; i < _near.length; i++)
          gm.Marker(
            markerId: gm.MarkerId('gym$i'),
            position: _g(_near[i].point),
            icon: gm.BitmapDescriptor.defaultMarkerWithHue(gm.BitmapDescriptor.hueAzure),
            infoWindow: gm.InfoWindow(title: _near[i].title),
            onTap: () {
              _name.text = _near[i].title;
              _go(_near[i].point, zoom: 17);
            },
          ),
        gm.Marker(markerId: gm.MarkerId('pin'), position: _g(_pin), icon: gm.BitmapDescriptor.defaultMarkerWithHue(gm.BitmapDescriptor.hueOrange), zIndex: 1),
      },
    );
  }

  Widget _freeMap() {
    return FlutterMap(
              mapController: _mc,
              options: MapOptions(
                initialCenter: _pin,
                initialZoom: 15,
                onTap: (_, p) => _pick(p),
              ),
              children: [
                TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.saviorfitlogger.app'),
                CircleLayer(circles: [
                  CircleMarker(point: _pin, radius: kGymRadius, useRadiusInMeter: true, color: gold.withOpacity(.2), borderColor: gold, borderStrokeWidth: 2),
                ]),
                MarkerLayer(markers: [
                  for (final g in _near)
                    Marker(
                      point: g.point,
                      width: 40,
                      height: 40,
                      child: GestureDetector(
                        onTap: () {
                          _name.text = g.title;
                          _go(g.point, zoom: 17);
                        },
                        child: Container(
                          decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: Border.all(color: gold, width: 2)),
                          child: Icon(Icons.fitness_center, size: 20, color: gold),
                        ),
                      ),
                    ),
                  Marker(point: _pin, width: 48, height: 56, alignment: Alignment.topCenter, child: Icon(Icons.location_on, size: 48, color: gold)),
                ]),
                RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
              ],
            );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: IconThemeData(color: txt),
        title: Text('Add gym', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
      ),
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            _google ? _googleMap() : _freeMap(),
            Positioned(
              left: 12,
              right: 12,
              top: 10,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  height: 48,
                  padding: EdgeInsets.only(left: 16, right: 4),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24), border: Border.all(color: line)),
                  child: Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _q,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => _search(),
                        style: TextStyle(fontSize: 15, color: txt),
                        decoration: InputDecoration(border: InputBorder.none, hintText: 'Search for your gym', hintStyle: TextStyle(color: dim)),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Search',
                      icon: _searching ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: gold)) : Icon(Icons.search, color: gold),
                      onPressed: _searching ? null : _search,
                    ),
                  ]),
                ),
                if (_hits.isNotEmpty)
                  Container(
                    margin: EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: line)),
                    child: Column(children: [
                      for (final h in _hits)
                        InkWell(
                          onTap: () {
                            if (_google) _name.text = h.title;
                            _go(h.point);
                            setState(() => _hits = []);
                          },
                          child: Padding(
                            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(children: [
                              Icon(Icons.place_outlined, size: 18, color: gold),
                              SizedBox(width: 10),
                              Expanded(child: Text(h.address.isEmpty ? h.title : '${h.title}\n${h.address}', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: txt))),
                            ]),
                          ),
                        ),
                    ]),
                  ),
              ]),
            ),
            Positioned(
              right: 12,
              bottom: 90,
              child: PressFx(
                child: GestureDetector(
                  onTap: _findNear,
                  child: Container(
                    height: 44,
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(22)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _finding ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: bg)) : Icon(Icons.fitness_center, size: 18, color: bg),
                      SizedBox(width: 8),
                      Text('Find gyms near me', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: bg)),
                    ]),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 34,
              child: PressFx(
                child: GestureDetector(
                  onTap: _mine,
                  child: Container(
                    height: 44,
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(22), border: Border.all(color: gold.withOpacity(.6))),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.my_location, size: 18, color: gold),
                      SizedBox(width: 8),
                      Text('Use my location', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: gold)),
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
          decoration: BoxDecoration(color: bg, border: Border(top: BorderSide(color: line))),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_msg.isNotEmpty) Padding(padding: EdgeInsets.only(bottom: 8), child: Text(_msg, style: TextStyle(fontSize: 13, color: dim))),
            Text('Tap the map to move the pin. Counts as "at the gym" within ${kGymRadius.round()} m.', style: TextStyle(fontSize: 13, color: dim)),
            SizedBox(height: 10),
            TextField(
              controller: _name,
              style: TextStyle(fontSize: 16, color: txt),
              decoration: InputDecoration(
                labelText: 'Gym name',
                labelStyle: TextStyle(color: dim),
                filled: true,
                fillColor: panel,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: line)),
              ),
            ),
            SizedBox(height: 12),
            PressFx(
              child: GestureDetector(
                onTap: _save,
                child: Container(
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                  child: Text('SAVE GYM', style: TextStyle(fontFamily: 'Oswald', fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: Colors.black)),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Card on the Log screen: shows up when you open the app at a saved gym.
class GymHere extends StatefulWidget {
  GymHere({super.key, required this.onStart, required this.busy, required this.active});
  final VoidCallback onStart;
  final bool busy;
  final bool active;
  @override
  State<GymHere> createState() => _GymHereState();
}

class _GymHereState extends State<GymHere> with WidgetsBindingObserver {
  String? _at;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GymStore.list.addListener(_check);
    GymStore.load().then((_) => _check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GymStore.list.removeListener(_check);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final gyms = GymStore.list.value;
    if (gyms.isEmpty) {
      if (_at != null && mounted) setState(() => _at = null);
      return;
    }
    if (!await GymLoc.ensure()) return;
    final p = await GymLoc.now();
    if (p == null || !mounted) return;
    String? found;
    for (final g in gyms) {
      final d = Geolocator.distanceBetween(p.latitude, p.longitude, g.lat, g.lng);
      if (d <= kGymRadius + 30) {
        found = g.name;
        break;
      }
    }
    if (mounted && found != _at) setState(() => _at = found);
  }

  @override
  Widget build(BuildContext context) {
    final at = _at;
    if (at == null || widget.active) return SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Container(
        padding: EdgeInsets.all(16),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gold.withOpacity(.55))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: gold, shape: BoxShape.circle), child: Icon(Icons.place, color: Colors.black, size: 24)),
            SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('YOU ARE HERE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2, color: gold)),
                Text(at, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
              ]),
            ),
          ]),
          SizedBox(height: 12),
          PressFx(
            child: GestureDetector(
              onTap: widget.busy ? null : widget.onStart,
              child: Container(
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                child: Text('START WORKOUT', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: Colors.black)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

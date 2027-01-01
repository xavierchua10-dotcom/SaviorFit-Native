import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'ex_lib.dart';
import 'models.dart';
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
  static String get _uid => FirebaseAuth.instance.currentUser?.uid ?? 'guest';
  static String get _key => 'sf_gyms_v1_$_uid';
  static final ValueNotifier<List<Gym>> list = ValueNotifier<List<Gym>>(<Gym>[]);
  static String? _owner; // whose gyms are loaded

  static Future<void> load() async {
    final uid = _uid;
    if (_owner == uid) return;
    _owner = uid;
    var found = <Gym>[];
    try {
      final p = await SharedPreferences.getInstance();
      final j = jsonDecode(await _read(p, _key, ['sf_gyms_v1']) ?? '[]');
      if (j is List) found = [for (final x in j) if (Gym.fromJson(x) != null) Gym.fromJson(x)!];
    } catch (_) {}
    list.value = found;
  }

  /// Saves [g] in place of any saved gym at the same spot, so the newest choice wins.
  static Future<void> replaceHere(Gym g) async {
    await load();
    list.value = [for (final x in list.value) if (Geolocator.distanceBetween(x.lat, x.lng, g.lat, g.lng) > kGymRadius + 30) x, g];
    await _save();
  }

  /// Adds gyms from a backup file that are not saved yet. Returns how many.
  static Future<int> restore(dynamic j) async {
    await load();
    if (j is! List) return 0;
    var n = 0;
    for (final x in j) {
      final g = Gym.fromJson(x);
      if (g == null || list.value.any((o) => Geolocator.distanceBetween(o.lat, o.lng, g.lat, g.lng) <= kGymRadius)) continue;
      list.value = [...list.value, g];
      n++;
    }
    if (n > 0) await _save();
    return n;
  }

  /// Removes everything about gyms for this account from the phone.
  static Future<void> wipe() async {
    try {
      final p = await SharedPreferences.getInstance();
      for (final k in [_key, GymPlaces._key, 'sf_gyms_v1', 'sf_spotsv1', 'sf_places_v1']) {
        await p.remove(k);
      }
    } catch (_) {}
    list.value = <Gym>[];
    GymPlaces.changed.value++;
  }

  static Future<void> _save() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode([for (final g in list.value) g.toJson()]));
    } catch (_) {}
  }

  static Future<void> add(Gym g) async {
    await load();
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

/// Reads this account's entry. Data saved before it was kept per account moves to the first one that opens it.
Future<String?> _read(SharedPreferences p, String key, List<String> older) async {
  final mine = p.getString(key);
  if (mine != null) return mine;
  final all = <dynamic>[];
  for (final shared in older) {
    try {
      final j = jsonDecode(p.getString(shared) ?? '[]');
      if (j is List) all.addAll(j);
    } catch (_) {}
  }
  if (all.isEmpty) return null;
  final merged = jsonEncode(all);
  await p.setString(key, merged);
  for (final k in older) {
    await p.remove(k);
  }
  return merged;
}

/// A spot where workouts were finished. Kept on the phone only.
class _Place {
  _Place(this.lat, this.lng, this.visits, this.sessionId, [List<String>? ids]) : ids = ids ?? <String>[sessionId];
  final double lat;
  final double lng;
  int visits;
  String sessionId; // the last workout finished here
  final List<String> ids; // every workout finished here, for best lifts

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'visits': visits, 'session': sessionId, 'ids': ids};
}

/// The app learns gyms by itself: finish a workout twice at one spot and it is recognised.
class GymPlaces {
  static String get _key => 'sf_places_v1_${GymStore._uid}';
  static const _askedKey = 'sf_spotsasked';
  static final ValueNotifier<int> changed = ValueNotifier<int>(0);

  static Future<List<_Place>> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final j = jsonDecode(await _read(p, _key, ['sf_spotsv1', 'sf_places_v1']) ?? '[]');
      if (j is! List) return <_Place>[];
      final out = <_Place>[];
      for (final x in j) {
        if (x is! Map || x['lat'] is! num || x['lng'] is! num) continue;
        final s = _Place((x['lat'] as num).toDouble(), (x['lng'] as num).toDouble(), x['visits'] is int ? x['visits'] as int : 1, '${x['session']}', x['ids'] is List ? [for (final i in x['ids'] as List) '$i'] : null);
        final same = _near(out, s.lat, s.lng);
        if (same == null) {
          out.add(s);
        } else {
          // one spot, two records: keep both histories
          final added = s.ids.where((i) => !same.ids.contains(i)).toList();
          same.ids.addAll(added);
          same.visits += added.length;
        }
      }
      return out;
    } catch (_) {
      return <_Place>[];
    }
  }

  static Future<void> _save(List<_Place> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode([for (final x in l) x.toJson()]));
    changed.value++;
  }

  static _Place? _near(List<_Place> l, double lat, double lng) {
    for (final x in l) {
      if (Geolocator.distanceBetween(lat, lng, x.lat, x.lng) <= kGymRadius + 30) return x;
    }
    return null;
  }

  /// Looks up where you are, so your last numbers from this spot come first.
  static Future<void> locate() async {
    try {
      final l = await _load();
      if (l.isEmpty) {
        UserData.hereIds = <String>{};
        return;
      }
      if (!await GymLoc.ensure()) return;
      final p = await GymLoc.now();
      if (p == null) return;
      UserData.hereIds = {...?_near(l, p.latitude, p.longitude)?.ids};
    } catch (_) {}
  }

  /// Call when a workout is finished. Asks for location only the first time.
  static Future<void> record(String sessionId) async {
    try {
      final p = await SharedPreferences.getInstance();
      final ask = !(p.getBool(_askedKey) ?? false);
      if (ask) await p.setBool(_askedKey, true);
      if (!await GymLoc.ensure(ask: ask)) return;
      // A fresh reading only: an old position could mark the wrong place.
      final at = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
      final l = await _load();
      final here = _near(l, at.latitude, at.longitude);
      if (here == null) {
        l.add(_Place(at.latitude, at.longitude, 1, sessionId));
      } else if (here.sessionId != sessionId) {
        here.visits++;
        here.sessionId = sessionId;
        here.ids.add(sessionId);
      }
      await _save(l);
    } catch (_) {}
  }

  static Future<void> forget() async => _save(<_Place>[]);

  static Future<List<Map<String, dynamic>>> export() async => [for (final x in await _load()) x.toJson()];

  /// Adds visited spots from a backup file that are not here yet. Returns how many.
  static Future<int> restore(dynamic j) async {
    if (j is! List) return 0;
    final l = await _load();
    var n = 0;
    for (final x in j) {
      if (x is! Map || x['lat'] is! num || x['lng'] is! num) continue;
      final la = (x['lat'] as num).toDouble(), lo = (x['lng'] as num).toDouble();
      final ids = x['ids'] is List ? [for (final i in x['ids'] as List) '$i'] : <String>['${x['session']}'];
      final same = _near(l, la, lo);
      if (same == null) {
        l.add(_Place(la, lo, x['visits'] is int ? x['visits'] as int : 1, '${x['session']}', ids));
        n++;
      } else {
        final added = ids.where((i) => !same.ids.contains(i)).toList();
        if (added.isEmpty) continue;
        same.ids.addAll(added);
        same.visits += added.length;
        n++;
      }
    }
    if (n > 0) await _save(l);
    return n;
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

class GymAnswer {
  GymAnswer(this.text, {this.next, this.find = false});
  final String text;
  final WorkoutSession? next; // offer to start this one
  final bool find; // offer the Find gym map
}

/// Gym and location questions the assistant answers on the phone itself. Nothing is sent to the AI.
class GymBrain {
  static final _find = RegExp(r'\b(find|nearest|closest|search for)\b[^.?!]*\bgyms?\b|\bgyms? (near|nearby|around)\b');
  static final _where = RegExp(r'\b(which|what) gym\b|\bwhere am i\b|\bam i at (the|my|a) gym\b');
  static final _visits = RegExp(r'\b(how many|how often)\b[^.?!]*\b(gym|here)\b|\b(gym )?visits?\b[^.?!]*\bthis month\b');
  static final _next = RegExp(r'\bwhat (should|do|can) i (do|train)\b[^.?!]*\b(here|at (this|the|my) gym)\b|\bnext here\b');
  static final _lifts = RegExp(r'\b(what did i|my best|best lifts?|last (workout|session)|records?)\b[^.?!]*\b(here|at (this|the|my) gym)\b');

  static bool asks(String low) => [_find, _where, _visits, _next, _lifts].any((r) => r.hasMatch(low));

  static Future<GymAnswer> answer(String low, UserData data) async {
    if (_find.hasMatch(low)) return GymAnswer('I can show gyms near you on the map.', find: true);
    await GymStore.load();
    if (!await GymLoc.ensure(ask: true)) return GymAnswer('I can’t read your location. Turn location on, allow it for SaviorFit, then ask me again.');
    final p = await GymLoc.now();
    if (p == null) return GymAnswer('I couldn’t get your location just now. Try again in a moment.');
    String? name;
    var best = kGymRadius + 30;
    for (final g in GymStore.list.value) {
      final d = Geolocator.distanceBetween(p.latitude, p.longitude, g.lat, g.lng);
      if (d <= best) {
        name = g.name;
        best = d;
      }
    }
    final ids = <String>{...?GymPlaces._near(await GymPlaces._load(), p.latitude, p.longitude)?.ids};
    UserData.hereIds = ids;
    final here = [for (final s in data.done) if (ids.contains(s.id)) s];
    final at = name ?? 'this spot';
    if (name == null && here.isEmpty) return GymAnswer('You’re not at a saved gym, and you haven’t finished a workout at this spot yet.', find: true);
    if (_where.hasMatch(low)) return GymAnswer(name == null ? 'No saved gym here, but you have trained at this spot before.' : 'You’re at $name.', find: name == null);
    if (here.isEmpty) return GymAnswer('You’re at $at. No finished workout here yet. Finish one and I’ll remember it.');
    if (_visits.hasMatch(low)) {
      final now = DateTime.now();
      final days = {for (final s in here) if (s.when != null && s.when!.year == now.year && s.when!.month == now.month) s.when!.day}.length;
      return GymAnswer('You finished workouts at $at on $days day${days == 1 ? '' : 's'} this month.');
    }
    if (_next.hasMatch(low)) {
      final next = _nextHere(data, ids);
      if (next == null) return GymAnswer('I don’t have enough history at $at yet.');
      return GymAnswer('At $at, do ${next.title} next. You last did it here ${_ago(next.when!)}.', next: data.active?.exercises.isNotEmpty ?? false ? null : next);
    }
    final lifts = _bestLifts(data, ids);
    final last = here.first;
    return GymAnswer('At $at you last did ${last.title}${last.when == null ? '' : ' (${_ago(last.when!)})'}.${lifts.isEmpty ? '' : '\n\nBest lifts here:\n${lifts.join('\n')}'}');
  }

  static void openFind(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _FindGymScreen()));
}

/// "My gyms" list, opened from Profile.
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
      found.addAll(await _byName(q, _pin));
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
      found.addAll(await _nearby(c0, 3000));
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

class _Route {
  _Route(this.points, this.meters, this.seconds);
  final List<LatLng> points;
  final int meters;
  final int seconds;
  String get minutes => '${(seconds / 60).ceil()} min';
  String get far => meters < 1000 ? '$meters m' : '${(meters / 1000).toStringAsFixed(1)} km';
}

/// Unpacks Google's encoded line into map points.
List<LatLng> _decodeLine(String e) {
  final out = <LatLng>[];
  var i = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, result = 0, b = 0;
    do {
      b = e.codeUnitAt(i++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
  }

  while (i < e.length) {
    lat += next();
    lng += next();
    out.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return out;
}

/// Driving route from Google Routes. Null if it cannot be had; the map still works.
Future<_Route?> _drive(LatLng from, LatLng to) async {
  final c = HttpClient()..connectionTimeout = Duration(seconds: 8);
  Map<String, dynamic> at(LatLng p) => {
        'location': {
          'latLng': {'latitude': p.latitude, 'longitude': p.longitude}
        }
      };
  try {
    final req = await c.postUrl(Uri.https('routes.googleapis.com', '/directions/v2:computeRoutes'));
    req.headers.set('Content-Type', 'application/json; charset=utf-8');
    req.headers.set('X-Goog-Api-Key', _mapsKey);
    req.headers.set('X-Goog-FieldMask', 'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline');
    req.headers.set('X-Android-Package', _androidPkg);
    req.headers.set('X-Android-Cert', _androidCert);
    req.add(utf8.encode(jsonEncode({'origin': at(from), 'destination': at(to), 'travelMode': 'DRIVE'})));
    final res = await req.close().timeout(Duration(seconds: 15));
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode != 200) return null;
    final r = jsonDecode(text)['routes'][0];
    final points = _decodeLine(r['polyline']['encodedPolyline'] as String);
    if (points.length < 2) return null;
    final seconds = int.parse('${r['duration']}'.replaceAll('s', ''));
    return _Route(points, (r['distanceMeters'] as num).toInt(), seconds);
  } catch (_) {
    return null;
  } finally {
    c.close();
  }
}

Future<dynamic> _getJson(Uri url) async {
  final c = HttpClient()..connectionTimeout = Duration(seconds: 8);
  try {
    final req = await c.getUrl(url);
    req.headers.set('User-Agent', 'SaviorFit/1.0 (gym picker)');
    final res = await req.close().timeout(Duration(seconds: 20));
    return jsonDecode(await res.transform(utf8.decoder).join());
  } finally {
    c.close();
  }
}

/// Gyms within [radius] metres, closest first.
Future<List<_Hit>> _nearby(LatLng at, double radius) async {
  final found = <_Hit>[];
  if (_google) {
    found.addAll(await _places('searchNearby', {
      'includedTypes': ['gym', 'fitness_center'],
      'maxResultCount': 20,
      'rankPreference': 'DISTANCE',
      'locationRestriction': _circle(at, radius),
    }));
    return found;
  }
  final a = 'around:${radius.round()},${at.latitude},${at.longitude}';
  final q = '[out:json][timeout:15];(nwr["leisure"="fitness_centre"]($a);nwr["amenity"="gym"]($a);nwr["leisure"="sports_centre"]["sport"~"fitness|gym"]($a););out center 40;';
  final j = await _getJson(Uri.https('overpass-api.de', '/api/interpreter', {'data': q}));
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
  double far(_Hit h) => Geolocator.distanceBetween(at.latitude, at.longitude, h.point.latitude, h.point.longitude);
  found.sort((x, y) => far(x).compareTo(far(y)));
  return found;
}

/// Places matching what was typed, favouring ones close to [near].
Future<List<_Hit>> _byName(String q, LatLng near) async {
  if (_google) return _places('searchText', {'textQuery': q, 'maxResultCount': 5, 'locationBias': _circle(near, 30000)});
  final j = await _getJson(Uri.https('nominatim.openstreetmap.org', '/search', {'q': q, 'format': 'jsonv2', 'limit': '5'}));
  final found = <_Hit>[];
  if (j is List) {
    for (final x in j) {
      if (x is! Map) continue;
      final la = double.tryParse('${x['lat']}');
      final lo = double.tryParse('${x['lon']}');
      if (la == null || lo == null) continue;
      found.add(_Hit('${x['display_name'] ?? q}', LatLng(la, lo)));
    }
  }
  return found;
}

Widget _wideButton(String label, VoidCallback onTap, {bool filled = false}) {
  return PressFx(
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: filled ? gold : null, borderRadius: BorderRadius.circular(14), border: Border.all(color: gold.withOpacity(.6))),
        child: Text(label, style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: 1.5, color: filled ? Colors.black : gold)),
      ),
    ),
  );
}

/// Opens Google Maps (or the browser) with directions to [to].
Future<void> _directions(BuildContext context, LatLng to) async {
  var ok = false;
  try {
    ok = await launchUrl(Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': '${to.latitude},${to.longitude}'}), mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open Maps.')));
}

String _away(LatLng from, LatLng to) {
  final d = Geolocator.distanceBetween(from.latitude, from.longitude, to.latitude, to.longitude);
  return d < 1000 ? '${d.round()} m away' : '${(d / 1000).toStringAsFixed(1)} km away';
}

/// The three heaviest lifts among the workouts finished at one spot.
List<String> _bestLifts(UserData data, Iterable<String> ids) {
  final here = ids.toSet();
  final best = <String, SetEntry>{};
  for (final s in data.done) {
    if (!here.contains(s.id)) continue;
    for (final e in s.exercises) {
      if (e.cardio) continue;
      for (final x in e.sets) {
        final old = best[e.name];
        if (x.kg > 0 && (old == null || x.kg > old.kg || (x.kg == old.kg && x.reps > old.reps))) best[e.name] = x;
      }
    }
  }
  final l = best.entries.toList()..sort((a, b) => b.value.kg.compareTo(a.value.kg));
  return [for (final b in l.take(3)) '${b.key}: ${Eff.isHold(b.key) ? holdSet(b.value.kg, b.value.reps, data.unit) : '${data.w(b.value.kg)} ${data.unit} × ${b.value.reps}'}'];
}

/// What to do next at this gym: the workout not done here for the longest, leaving out
/// muscles already trained in the last day and a half (anywhere).
WorkoutSession? _nextHere(UserData data, Iterable<String> ids) {
  final here = ids.toSet();
  var mine = [for (final s in data.done) if (here.contains(s.id) && s.exercises.isNotEmpty && s.when != null) s];
  if (mine.isEmpty) return null;
  final now = DateTime.now();
  final fresh = [for (final s in mine) if (now.difference(s.when!).inDays <= 60) s];
  if (fresh.isNotEmpty) mine = fresh;
  final latest = <String, WorkoutSession>{};
  for (final s in mine) {
    final k = s.title.trim().toLowerCase();
    final old = latest[k];
    if (old == null || s.when!.isAfter(old.when!)) latest[k] = s;
  }
  final order = latest.values.toList()..sort((a, b) => a.when!.compareTo(b.when!));
  final tired = <String>{
    for (final s in data.done)
      if (s.when != null && now.difference(s.when!).inHours < 36)
        for (final e in s.exercises) e.muscle
  };
  for (final s in order) {
    final hit = s.exercises.where((e) => tired.contains(e.muscle)).length;
    if (hit * 2 < s.exercises.length) return s;
  }
  return order.first;
}

String _ago(DateTime d) {
  final n = DateTime.now();
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  if (days <= 0) return 'today';
  return days == 1 ? 'yesterday' : '$days days ago';
}

/// A map with a marker for each spot. Follows the chosen one.
class _PinMap extends StatefulWidget {
  _PinMap({required this.pins, required this.selected, required this.me, required this.onSelect, this.inset = EdgeInsets.zero, this.recenter = 0, this.route = const [], this.onlySelected = false});
  final bool onlySelected; // hide the other pins once one is picked
  final List<LatLng> route; // road line to the picked gym
  final EdgeInsets inset; // parts of the map covered by the search bar and list
  final int recenter; // bump to jump back to where you are
  final List<_Hit> pins;
  final int? selected;
  final LatLng? me;
  final void Function(int) onSelect;
  @override
  State<_PinMap> createState() => _PinMapState();
}

class _PinMapState extends State<_PinMap> {
  final MapController _mc = MapController();
  gm.GoogleMapController? _gc;

  bool _shows(int i) => !widget.onlySelected || widget.selected == null || widget.selected == i;

  LatLng get _focus {
    final i = widget.selected;
    if (i != null && i < widget.pins.length) return widget.pins[i].point;
    return widget.me ?? (widget.pins.isNotEmpty ? widget.pins.first.point : LatLng(3.1390, 101.6869));
  }

  void _move() {
    final p = _focus;
    final zoom = widget.selected == null ? 14.0 : 16.0;
    try {
      final r = widget.route;
      if (_google && r.length > 1) {
        // show the whole way there
        var s = r.first.latitude, n = s, w = r.first.longitude, e = w;
        for (final q in r) {
          if (q.latitude < s) s = q.latitude;
          if (q.latitude > n) n = q.latitude;
          if (q.longitude < w) w = q.longitude;
          if (q.longitude > e) e = q.longitude;
        }
        _gc?.animateCamera(gm.CameraUpdate.newLatLngBounds(gm.LatLngBounds(southwest: gm.LatLng(s, w), northeast: gm.LatLng(n, e)), 48));
      } else if (_google) {
        _gc?.animateCamera(gm.CameraUpdate.newLatLngZoom(gm.LatLng(p.latitude, p.longitude), zoom));
      } else {
        _mc.move(p, zoom);
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(_PinMap old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected || old.me != widget.me || old.pins.length != widget.pins.length || old.recenter != widget.recenter || old.route.length != widget.route.length) _move();
  }

  @override
  void dispose() {
    _mc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    if (_google) {
      final f = _focus;
      return gm.GoogleMap(
        padding: widget.inset,
        initialCameraPosition: gm.CameraPosition(target: gm.LatLng(f.latitude, f.longitude), zoom: 14),
        onMapCreated: (c) {
          _gc = c;
          _move();
        },
        myLocationEnabled: me != null,
        myLocationButtonEnabled: false,
        mapToolbarEnabled: false,
        zoomControlsEnabled: false,
        polylines: {
          if (widget.route.length > 1) ...[
            gm.Polyline(polylineId: gm.PolylineId('edge'), color: Colors.white, width: 11, zIndex: 1, points: [for (final q in widget.route) gm.LatLng(q.latitude, q.longitude)]),
            gm.Polyline(polylineId: gm.PolylineId('way'), color: Color(0xFF1A73E8), width: 6, zIndex: 2, points: [for (final q in widget.route) gm.LatLng(q.latitude, q.longitude)]),
          ],
        },
        markers: {
          for (var i = 0; i < widget.pins.length; i++)
            if (_shows(i))
            gm.Marker(
              markerId: gm.MarkerId('p$i'),
              position: gm.LatLng(widget.pins[i].point.latitude, widget.pins[i].point.longitude),
              icon: gm.BitmapDescriptor.defaultMarkerWithHue(i == widget.selected ? gm.BitmapDescriptor.hueOrange : gm.BitmapDescriptor.hueAzure),
              infoWindow: gm.InfoWindow(title: widget.pins[i].title),
              onTap: () => widget.onSelect(i),
            ),
        },
      );
    }
    return FlutterMap(
      mapController: _mc,
      options: MapOptions(initialCenter: _focus, initialZoom: 14),
      children: [
        TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.saviorfitlogger.app'),
        MarkerLayer(markers: [
          if (me != null) Marker(point: me, width: 20, height: 20, child: Container(decoration: BoxDecoration(color: Color(0xFF3B82F6), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)))),
          for (var i = 0; i < widget.pins.length; i++)
            if (_shows(i))
            Marker(
              point: widget.pins[i].point,
              width: 40,
              height: 40,
              child: GestureDetector(
                onTap: () => widget.onSelect(i),
                child: Container(
                  decoration: BoxDecoration(color: i == widget.selected ? gold : bg, shape: BoxShape.circle, border: Border.all(color: gold, width: 2)),
                  child: Icon(Icons.fitness_center, size: 20, color: i == widget.selected ? Colors.black : gold),
                ),
              ),
            ),
        ]),
        Padding(padding: widget.inset, child: RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')])),
      ],
    );
  }
}

/// "Find gym": gyms near you on a map, with distance and directions.
class _FindGymScreen extends StatefulWidget {
  _FindGymScreen();
  @override
  State<_FindGymScreen> createState() => _FindGymScreenState();
}

class _FindGymScreenState extends State<_FindGymScreen> with WidgetsBindingObserver {
  final TextEditingController _q = TextEditingController();
  LatLng? _me;
  List<_Hit> _list = [];
  int? _sel;
  int _recenter = 0;
  bool _loading = true;
  String _msg = '';
  bool _off = false; // location is switched off or not allowed
  final Map<LatLng, _Route> _routes = {}; // kept so a second tap costs nothing
  final Set<LatLng> _asking = {};

  Future<void> _select(int i) async {
    setState(() => _sel = i);
    final me = _me;
    if (!_google || me == null || i >= _list.length) return;
    final to = _list[i].point;
    if (_routes.containsKey(to) || !_asking.add(to)) return;
    final r = await _drive(me, to);
    _asking.remove(to);
    if (r != null && mounted && _me == me) setState(() => _routes[to] = r);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _around();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _q.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // back from the phone's settings: try again
    if (state == AppLifecycleState.resumed && _off) _around();
  }

  Future<void> _turnOn() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        await Geolocator.openLocationSettings();
      } else if (await Geolocator.checkPermission() == LocationPermission.deniedForever) {
        await Geolocator.openAppSettings();
      } else {
        await _around();
      }
    } catch (_) {}
  }

  Future<void> _run(Future<List<_Hit>> Function() search, String empty) async {
    setState(() {
      _loading = true;
      _msg = '';
      _list = [];
      _sel = null;
    });
    var found = <_Hit>[];
    var msg = '';
    try {
      found = await search();
      if (found.isEmpty) msg = empty;
    } on _Busy {
      msg = 'Search is busy today. Add your gym from My gyms on Log.';
    } catch (_) {
      msg = 'Search needs internet.';
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _list = found;
      _msg = msg;
    });
  }

  Future<void> _around() async {
    final p = await GymLoc.ensure(ask: true) ? await GymLoc.now() : null;
    if (!mounted) return;
    if (p == null) {
      final allowed = await GymLoc.ensure();
      if (!mounted) return;
      setState(() {
        _off = !allowed;
        _loading = false;
        _msg = 'Could not get your location. Turn it on, or type the gym name.';
      });
      return;
    }
    final me = LatLng(p.latitude, p.longitude);
    setState(() {
      if (_me != me) _routes.clear();
      _me = me;
      _off = false;
      _msg = '';
    });
    await _run(() => _nearby(me, 3000), 'No gym found near you. Type its name.');
  }

  Future<void> _search() async {
    final q = _q.text.trim();
    if (q.isEmpty || _loading) return;
    FocusScope.of(context).unfocus();
    await _run(() => _byName(q, _me ?? LatLng(3.1390, 101.6869)), 'No place found. Try another name.');
    if (mounted && _list.isNotEmpty) _select(0);
  }

  Future<void> _choose(_Hit h) async {
    final me = _me;
    // Standing near it: remember where you are, so it is recognised next time (big malls).
    var at = h.point;
    if (me != null && Geolocator.distanceBetween(me.latitude, me.longitude, h.point.latitude, h.point.longitude) <= 300) at = me;
    final name = h.title.split(',').first.trim();
    final gym = Gym(name: name, lat: at.latitude, lng: at.longitude);
    final here = me != null && at == me;
    final known = GymStore.list.value.any((g) => g.name == name && Geolocator.distanceBetween(g.lat, g.lng, at.latitude, at.longitude) <= kGymRadius);
    if (here) {
      await GymStore.replaceHere(gym);
    } else if (!known) {
      await GymStore.add(gym);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name saved to My gyms.')));
    Navigator.of(context).pop();
  }

  Widget _go(_Hit h) => OutlinedButton(
        onPressed: () => _directions(context, h.point),
        style: OutlinedButton.styleFrom(foregroundColor: gold, side: BorderSide(color: gold), shape: StadiumBorder(), minimumSize: Size(64, 44)),
        child: Text('Go', style: TextStyle(fontWeight: FontWeight.w700)),
      );

  Widget _row(int i) {
    final h = _list[i];
    final me = _me;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line))),
      child: Row(children: [
        Expanded(
          child: InkWell(
            onTap: () => _select(i),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.title.split(',').first, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: txt)),
                if (me != null) Text(_away(me, h.point), style: TextStyle(fontSize: 13, color: dim)),
              ]),
            ),
          ),
        ),
        SizedBox(width: 12),
        _go(h),
      ]),
    );
  }

  /// The card for the gym you tapped.
  Widget _card(int i) {
    final h = _list[i];
    final me = _me;
    final way = _routes[h.point];
    final sub = [if (way == null && me != null) _away(me, h.point), if (h.address.isNotEmpty) h.address].join(' · ');
    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(context).padding.bottom),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.vertical(top: Radius.circular(28)), boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16)]),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(h.title.split(',').first, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: txt))),
          IconButton(tooltip: 'Close', onPressed: () => setState(() => _sel = null), icon: Icon(Icons.close, color: dim)),
        ]),
        if (way != null)
          Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: way.minutes, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: gold)),
              TextSpan(text: ' drive · ${way.far}', style: TextStyle(fontSize: 14, color: txt)),
            ])),
          ),
        if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: dim)),
        SizedBox(height: 14),
        Row(children: [
          _go(h),
          SizedBox(width: 10),
          Expanded(child: _wideButton('THIS IS MY GYM', () => _choose(h), filled: true)),
        ]),
      ]),
    );
  }

  Widget _searchBar() => Material(
        color: bg,
        elevation: 6,
        borderRadius: BorderRadius.circular(28),
        child: Row(children: [
          IconButton(tooltip: 'Back', icon: Icon(Icons.arrow_back, color: txt), onPressed: () => Navigator.of(context).pop()),
          Expanded(
            child: TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              style: TextStyle(fontSize: 16, color: txt),
              decoration: InputDecoration(hintText: 'Search gym name', hintStyle: TextStyle(color: dim), border: InputBorder.none),
            ),
          ),
          IconButton(tooltip: 'Search', icon: Icon(Icons.search, color: gold), onPressed: _search),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = media.size.height;
    final sel = _sel != null && _sel! < _list.length ? _sel : null;
    final way = sel == null ? null : _routes[_list[sel].point];
    final covered = sel == null ? height * .32 : (way == null ? 190 : 215) + media.padding.bottom;
    return Scaffold(
      backgroundColor: bg,
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        Positioned.fill(
          child: _PinMap(
            pins: _list,
            selected: sel,
            me: _me,
            recenter: _recenter,
            inset: EdgeInsets.only(top: media.padding.top + 72, bottom: covered),
            onSelect: _select,
            route: way?.points ?? const [],
            onlySelected: true,
          ),
        ),
        Positioned(left: 14, right: 14, top: media.padding.top + 8, child: _searchBar()),
        Positioned(
          right: 16,
          bottom: covered + 14,
          child: FloatingActionButton.small(
            heroTag: null,
            tooltip: 'My location',
            backgroundColor: bg,
            onPressed: () => setState(() {
              _sel = null;
              _recenter++;
            }),
            child: Icon(Icons.my_location, color: gold),
          ),
        ),
        if (sel != null)
          Positioned(left: 0, right: 0, bottom: 0, child: _card(sel))
        else
          DraggableScrollableSheet(
            initialChildSize: .32,
            minChildSize: .12,
            maxChildSize: .8,
            snap: true,
            snapSizes: [.32],
            builder: (_, scroll) => Container(
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.vertical(top: Radius.circular(28)), boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16)]),
              child: ListView(
                controller: scroll,
                padding: EdgeInsets.only(bottom: 16 + media.padding.bottom),
                children: [
                  Center(child: Container(width: 40, height: 5, margin: EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)))),
                  if (_loading) Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: gold))),
                  if (_msg.isNotEmpty) Padding(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8), child: Text(_msg, style: TextStyle(fontSize: 14, color: dim))),
                  if (_off) Padding(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8), child: _wideButton('TURN ON LOCATION', _turnOn, filled: true)),
                  for (var i = 0; i < _list.length; i++) _row(i),
                ],
              ),
            ),
          ),
      ]),
    );
  }
}

/// Every spot where a workout was finished, on one map.
class _TrainedMapScreen extends StatefulWidget {
  _TrainedMapScreen({required this.data});
  final UserData data;
  @override
  State<_TrainedMapScreen> createState() => _TrainedMapScreenState();
}

class _TrainedMapScreenState extends State<_TrainedMapScreen> {
  List<_Place> _spots = [];
  List<_Hit> _pins = [];
  int? _sel;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await GymStore.load();
    final l = await GymPlaces._load();
    l.sort((a, b) => b.visits.compareTo(a.visits));
    String name(_Place x) {
      for (final g in GymStore.list.value) {
        if (Geolocator.distanceBetween(x.lat, x.lng, g.lat, g.lng) <= kGymRadius + 30) return g.name;
      }
      return 'Unsaved spot';
    }

    if (!mounted) return;
    setState(() {
      _spots = l;
      _pins = [for (final x in l) _Hit(name(x), LatLng(x.lat, x.lng))];
      _sel = l.isEmpty ? null : 0;
      _loading = false;
    });
  }

  Future<void> _forget() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: panel,
        title: Text('Forget remembered places?', style: TextStyle(color: txt, fontSize: 18, fontWeight: FontWeight.w700)),
        content: Text('Your visits to these gyms are cleared. This cannot be undone. Your workouts and saved gyms stay.', style: TextStyle(color: dim, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.of(d).pop(false), child: Text('Cancel', style: TextStyle(color: dim))),
          TextButton(onPressed: () => Navigator.of(d).pop(true), child: Text('Forget', style: TextStyle(color: Color(0xFFF87171), fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (yes != true) return;
    await GymPlaces.forget();
    await _load();
  }

  Widget _foot() => Column(mainAxisSize: MainAxisSize.min, children: [
        if (_spots.isNotEmpty) TextButton(onPressed: _forget, child: Text('Forget remembered places', style: TextStyle(color: dim, fontSize: 13))),
        Text('These stay on your phone and in backups you export. Maps use ${_google ? 'Google Maps' : 'OpenStreetMap'}.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 1.4, color: dim)),
      ]);

  @override
  Widget build(BuildContext context) {
    final i = _sel;
    final lifts = i == null ? <String>[] : _bestLifts(widget.data, _spots[i].ids);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        iconTheme: IconThemeData(color: txt),
        title: Text("Gyms you've been to", style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: gold))
          : i == null
              ? Padding(padding: EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text('Nothing here yet. Finish a workout at your gym with location on, and it shows up.', style: TextStyle(fontSize: 15, height: 1.4, color: dim)), SizedBox(height: 24), _foot()]))
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _PinMap(pins: _pins, selected: i, me: null, onSelect: (n) => setState(() => _sel = n))),
                  Container(
                    padding: EdgeInsets.fromLTRB(16, 14, 16, 14 + MediaQuery.of(context).padding.bottom),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                      Text(_pins[i].title, style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w600, color: txt)),
                      Text('${_spots[i].visits} ${_spots[i].visits == 1 ? 'visit' : 'visits'}', style: TextStyle(fontSize: 14, color: dim)),
                      for (final t in lifts) Padding(padding: EdgeInsets.only(top: 6), child: Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: txt))),
                      SizedBox(height: 12),
                      _wideButton('GO', () => _directions(context, _pins[i].point), filled: true),
                      _foot(),
                    ]),
                  ),
                ]),
    );
  }
}

/// Card on the Log screen: shows up when you open the app at a saved gym.
class GymHere extends StatefulWidget {
  GymHere({super.key, required this.onStart, required this.busy, required this.active, required this.data, required this.onRepeat});
  final VoidCallback onStart;
  final UserData data;
  final void Function(WorkoutSession) onRepeat;
  final bool busy;
  final bool active;
  /// True while this card is showing its own "Next here", so Log hides its other suggestion.
  static final ValueNotifier<bool> suggesting = ValueNotifier<bool>(false);
  @override
  State<GymHere> createState() => _GymHereState();
}

class _GymHereState extends State<GymHere> with WidgetsBindingObserver {
  String? _at;
  List<String> _ids = []; // workouts finished at this spot
  bool _known = false; // finished here at least twice

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    GymStore.list.addListener(_check);
    GymStore.load().then((_) => _check());
    GymPlaces.changed.addListener(_check);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    GymStore.list.removeListener(_check);
    GymPlaces.changed.removeListener(_check);
    scheduleMicrotask(() => GymHere.suggesting.value = false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final gyms = GymStore.list.value;
    final places = await GymPlaces._load();
    if (gyms.isEmpty && places.isEmpty) {
      UserData.hereIds = <String>{};
      if ((_at != null || _known) && mounted) {
        setState(() {
          _at = null;
          _known = false;
          _ids = [];
        });
      }
      return;
    }
    if (!await GymLoc.ensure()) return;
    final p = await GymLoc.now();
    if (p == null || !mounted) return;
    String? found;
    var best = kGymRadius + 30;
    for (final g in gyms) {
      final d = Geolocator.distanceBetween(p.latitude, p.longitude, g.lat, g.lng);
      if (d <= best) {
        found = g.name;
        best = d;
      }
    }
    final place = GymPlaces._near(places, p.latitude, p.longitude);
    final known = place != null && place.visits >= 2;
    final ids = place?.ids ?? <String>[];
    UserData.hereIds = ids.toSet();
    if (mounted && (found != _at || known != _known || ids.length != _ids.length)) {
      setState(() {
        _at = found;
        _known = known;
        _ids = ids;
      });
    }
  }

  /// Everything about your gyms, slid up from Log.
  void _myGyms() {
    GymStore.load();
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(sheet).size.height * .8),
          child: ValueListenableBuilder<List<Gym>>(
            valueListenable: GymStore.list,
            builder: (_, gyms, __) => ListView(shrinkWrap: true, padding: EdgeInsets.fromLTRB(20, 12, 20, 16), children: [
              Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(3)))),
              SizedBox(height: 14),
              Text('My gyms', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
              if (gyms.isEmpty) Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Text('No gym saved yet.', style: TextStyle(fontSize: 14, color: dim))),
              for (var i = 0; i < gyms.length; i++)
                Container(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line))),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(gyms[i].name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: txt)),
                        if (gyms[i].name == _at) Text("You're here", style: TextStyle(fontSize: 13, color: gold)),
                      ]),
                    ),
                    IconButton(tooltip: 'Remove gym', icon: Icon(Icons.delete_outline, color: dim), onPressed: () => GymStore.removeAt(i)),
                  ]),
                ),
              SizedBox(height: 16),
              _wideButton('FIND A GYM ON MAP', () {
                Navigator.of(sheet).pop();
                open(_FindGymScreen());
              }, filled: true),
              TextButton(
                onPressed: () {
                  Navigator.of(sheet).pop();
                  open(_TrainedMapScreen(data: widget.data));
                },
                child: Text("Gyms you've been to", style: TextStyle(color: txt, fontWeight: FontWeight.w700)),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(sheet).pop();
                  open(GymMapScreen());
                },
                child: Text('Gym not listed? Drop a pin', style: TextStyle(color: dim, fontSize: 13)),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _findButton() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: PressFx(
          child: GestureDetector(
            onTap: _myGyms,
            child: Container(
              height: 40,
              padding: EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: gold.withOpacity(.55))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.place_outlined, size: 18, color: gold),
                SizedBox(width: 6),
                Text('My gyms', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: gold)),
                Icon(Icons.arrow_drop_down, size: 20, color: gold),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  void _tell(bool on) {
    if (GymHere.suggesting.value == on) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => GymHere.suggesting.value = on);
  }

  @override
  Widget build(BuildContext context) {
    final at = _at;
    final shown = !widget.active && (at != null || _known);
    final next = shown ? _nextHere(widget.data, _ids) : null;
    _tell(next != null);
    if (widget.active) return SizedBox.shrink();
    if (!shown) return _findButton();
    // today counts as a visit too
    final now = DateTime.now();
    final days = <int>{now.day};
    for (final s in widget.data.done) {
      final w = s.when;
      if (w != null && w.year == now.year && w.month == now.month && _ids.contains(s.id)) days.add(w.day);
    }
    final n = days.length;
    final th = (n % 100 >= 11 && n % 100 <= 13) ? 'th' : const ['th', 'st', 'nd', 'rd', 'th', 'th', 'th', 'th', 'th', 'th'][n % 10];
    return Padding(
      padding: EdgeInsets.only(bottom: 12),
      child: Container(
        padding: EdgeInsets.fromLTRB(14, 4, 14, next == null ? 4 : 14),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.place, color: gold, size: 18),
            SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: at ?? 'Your gym', style: TextStyle(color: txt, fontWeight: FontWeight.w700)),
                  TextSpan(text: ' · $n$th visit', style: TextStyle(color: gold, fontWeight: FontWeight.w600)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14),
              ),
            ),
            TextButton(onPressed: _myGyms, child: Text('My gyms ▾', style: TextStyle(color: dim, fontSize: 13, fontWeight: FontWeight.w700))),
          ]),
          if (next != null) Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(next.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
                Text('Last done here ${_ago(next.when!)}', style: TextStyle(fontSize: 13, color: dim)),
              ]),
            ),
            SizedBox(width: 12),
            PressFx(
              child: GestureDetector(
                onTap: widget.busy ? null : () => widget.onRepeat(next),
                child: Container(
                  height: 48,
                  padding: EdgeInsets.symmetric(horizontal: 24),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(14)),
                  child: Text('START', style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1, color: Colors.black)),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

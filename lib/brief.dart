import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'widgets.dart';

class BriefEntry {
  BriefEntry(this.id, this.time, this.message, this.tag);
  final String id;
  final DateTime time;
  final String message;
  final String tag;
  Map<String, dynamic> toJson() => {'id': id, 'time': time.toIso8601String(), 'message': message, 'tag': tag};
}

/// The Brief: a short diary of what changed and when. Kept on this phone only, like the web app.
/// Basic keeps 24 hours, Pro keeps 7 days.
class Brief {
  static String uid = 'guest';
  static bool pro = false;
  static List<BriefEntry>? _cache;
  static const _max = 300;

  static String get _key => 'brief_v1_$uid';

  /// Points the Brief at this account. A different account never sees the last one's entries.
  static void use(String id) {
    if (uid == id) return;
    uid = id;
    _cache = null;
  }

  static Duration get window => pro ? Duration(days: 7) : Duration(hours: 24);

  static Future<List<BriefEntry>> load() async {
    if (_cache != null) return _purge(_cache!);
    final who = uid;
    final p = await SharedPreferences.getInstance();
    if (who != uid) return load(); // the account changed while waiting
    if (_cache != null) return _purge(_cache!);
    final raw = p.getString(_key);
    final out = <BriefEntry>[];
    if (raw != null) {
      try {
        for (final m in jsonDecode(raw) as List) {
          final t = DateTime.tryParse('${m['time']}');
          if (t != null) out.add(BriefEntry('${m['id']}', t, '${m['message']}', '${m['tag'] ?? 'Log'}'));
        }
      } catch (_) {}
    }
    _cache = out;
    return _purge(out);
  }

  static List<BriefEntry> _purge(List<BriefEntry> l) {
    final cut = DateTime.now().subtract(window);
    l.removeWhere((e) => e.time.isBefore(cut));
    return l;
  }

  static Future<void> _save() async {
    final key = _key;
    final body = jsonEncode([for (final e in _cache ?? <BriefEntry>[]) e.toJson()]);
    final p = await SharedPreferences.getInstance();
    await p.setString(key, body);
  }

  /// Fire and forget. Never throws.
  static Future<void> log(String message, [String tag = 'Log']) async {
    try {
      final l = await load();
      l.insert(0, BriefEntry(DateTime.now().microsecondsSinceEpoch.toRadixString(36), DateTime.now(), message, tag));
      if (l.length > _max) l.removeRange(_max, l.length);
      _cache = l;
      await _save();
    } catch (_) {}
  }

  static Future<void> remove(String id) async {
    final l = await load();
    l.removeWhere((e) => e.id == id);
    _cache = l;
    await _save();
  }

  static Future<void> clear() async {
    _cache = [];
    await _save();
  }
}

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _day(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

class BriefScreen extends StatefulWidget {
  BriefScreen({super.key, required this.pro, this.onUpgrade});
  final bool pro;
  final VoidCallback? onUpgrade;
  @override
  State<BriefScreen> createState() => _BriefScreenState();
}

class _BriefScreenState extends State<BriefScreen> {
  List<BriefEntry>? list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final l = await Brief.load();
    if (mounted) setState(() => list = List.of(l));
  }

  Future<void> _export() async {
    final l = list ?? [];
    if (l.isEmpty) return;
    DateTime from = l.last.time, to = DateTime.now();
    final r = await showDateRangePicker(context: context, firstDate: DateTime(from.year, from.month, from.day), lastDate: to, initialDateRange: DateTimeRange(start: from, end: to));
    if (r == null) return;
    final end = DateTime(r.end.year, r.end.month, r.end.day, 23, 59, 59);
    final rows = l.where((e) => !e.time.isBefore(r.start) && !e.time.isAfter(end)).toList().reversed.toList();
    if (rows.isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Nothing in that date range')));
      return;
    }
    final text = rows.map((e) => '${_ymd(e.time)} ${_hm(e.time)} | ${e.message} [${e.tag}]').join('\n');
    await Share.share(text, subject: 'SaviorFit Brief');
  }

  @override
  Widget build(BuildContext context) {
    final l = list;
    final win = widget.pro ? '7 days' : '24h';
    String? last;
    final rows = <Widget>[];
    if (l != null) {
      for (final e in l) {
        final d = _day(e.time);
        if (d != last) {
          rows.add(Padding(padding: EdgeInsets.fromLTRB(2, 14, 0, 6), child: Text(d.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint))));
          last = d;
        }
        rows.add(Container(
          margin: EdgeInsets.only(bottom: 8),
          padding: EdgeInsets.fromLTRB(12, 10, 4, 10),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(22)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 46, child: Text(_hm(e.time), style: TextStyle(fontFamily: 'JBMono', fontSize: 12, color: dim))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.message, style: TextStyle(fontSize: 13.5, color: txt, height: 1.35)),
                SizedBox(height: 5),
                Container(padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(99)), child: Text(e.tag, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: gold))),
              ]),
            ),
            PressFx(child: IconButton(
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close, size: 16, color: faint),
              onPressed: () async {
                await Brief.remove(e.id);
                _load();
              },
            )),
          ]),
        ));
      }
    }
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('BRIEF', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600)),
          Text('Auto-clears after $win${widget.pro ? ' · PRO' : ''}', style: TextStyle(fontSize: 11, color: faint)),
        ]),
      ),
      body: l == null
          ? Center(child: CircularProgressIndicator(color: gold))
          : ListView(padding: EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              if (l.isEmpty) Padding(padding: EdgeInsets.only(top: 40), child: Text('Nothing logged in the last $win. Add, edit, or rename something in Log or History and it’ll show up here.', textAlign: TextAlign.center, style: TextStyle(color: dim, height: 1.5))),
              ...rows,
              if (!widget.pro && widget.onUpgrade != null)
                Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Row(children: [
                    Expanded(child: Text('Pro keeps this for 7 days instead of 24h.', style: TextStyle(fontSize: 12, color: dim))),
                    SrAction('Upgrade', onTap: widget.onUpgrade),
                  ]),
                ),
              if (l.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Row(children: [
                    Expanded(child: PressFx(child: OutlinedButton(onPressed: _export, child: Text('Export')))),
                    SizedBox(width: 10),
                    Expanded(
                      child: PressFx(child: OutlinedButton(
                        onPressed: () async {
                          await Brief.clear();
                          _load();
                        },
                        child: Text('Clear all'),
                      )),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

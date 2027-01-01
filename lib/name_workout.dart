import 'package:flutter/material.dart';
import 'theme.dart';
import 'widgets.dart';

/// Full-screen "name your workout" step after BUILD WORKOUT. Returns the name (can be empty), or null if cancelled.
Future<String?> askWorkoutName(BuildContext context) {
  return Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => NameWorkoutScreen()));
}

class NameWorkoutScreen extends StatefulWidget {
  NameWorkoutScreen({super.key});
  @override
  State<NameWorkoutScreen> createState() => _NameWorkoutScreenState();
}

class _NameWorkoutScreenState extends State<NameWorkoutScreen> {
  final ctl = TextEditingController();
  static const ideas = ['Push day', 'Pull day', 'Leg day', 'Upper body', 'Lower body', 'Full body'];

  @override
  void initState() {
    super.initState();
    ctl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _go() => Navigator.of(context).pop(ctl.text.trim());

  @override
  Widget build(BuildContext context) {
    final has = ctl.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        leading: IconButton(icon: Icon(Icons.close), tooltip: 'Close', onPressed: () => Navigator.of(context).pop(null)),
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 20),
              children: [
                Text('What are you training today?', style: TextStyle(fontSize: 33, height: 1.1, letterSpacing: -.3, fontWeight: FontWeight.w700, color: txt)),
                SizedBox(height: 26),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _go(),
                  style: TextStyle(fontFamily: 'Figtree', fontSize: 28, fontWeight: FontWeight.w700),
                  cursorColor: gold,
                  decoration: InputDecoration(
                    hintText: 'Name your workout',
                    hintStyle: TextStyle(color: faint.withOpacity(.55)),
                    counterText: '',
                    contentPadding: EdgeInsets.only(bottom: 12),
                    enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: has ? gold : line, width: 2)),
                    focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: gold, width: 2)),
                  ),
                ),
                SizedBox(height: 20),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final n in ideas)
                    PressFx(child: GestureDetector(
                      onTap: () => ctl.value = TextEditingValue(text: n, selection: TextSelection.collapsed(offset: n.length)),
                      child: Container(
                        height: 38,
                        padding: EdgeInsets.symmetric(horizontal: 15),
                        decoration: BoxDecoration(color: ctl.text.trim().toLowerCase() == n.toLowerCase() ? txt : panel, borderRadius: BorderRadius.circular(19)),
                        child: Center(widthFactor: 1, child: Text(n, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: ctl.text.trim().toLowerCase() == n.toLowerCase() ? bg : txt))),
                      ),
                    )),
                ]),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: double.infinity, child: TileBtn('Pick exercises', onTap: _go)),
            ]),
          ),
        ]),
      ),
    );
  }
}

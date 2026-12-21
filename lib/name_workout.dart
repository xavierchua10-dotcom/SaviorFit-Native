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
              padding: EdgeInsets.fromLTRB(24, 20, 24, 20),
              children: [
                Text('NEW WORKOUT', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 2, color: gold)),
                SizedBox(height: 10),
                Text('What are you training today?', style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, height: 1.1, color: dim)),
                SizedBox(height: 26),
                TextField(
                  controller: ctl,
                  autofocus: true,
                  maxLength: 40,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _go(),
                  style: TextStyle(fontFamily: 'Oswald', fontSize: 36, fontWeight: FontWeight.w700, letterSpacing: .5),
                  cursorColor: gold,
                  decoration: InputDecoration(
                    hintText: 'NAME YOUR WORKOUT',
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
                      onTap: () => ctl.value = TextEditingValue(text: n.toUpperCase(), selection: TextSelection.collapsed(offset: n.length)),
                      child: Container(
                        height: 38,
                        alignment: Alignment.center,
                        padding: EdgeInsets.symmetric(horizontal: 15),
                        decoration: BoxDecoration(
                          color: ctl.text.trim().toLowerCase() == n.toLowerCase() ? gold.withOpacity(.2) : panel2,
                          borderRadius: BorderRadius.circular(19),
                          border: Border.all(color: ctl.text.trim().toLowerCase() == n.toLowerCase() ? gold : line),
                        ),
                        child: Text(n, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: ctl.text.trim().toLowerCase() == n.toLowerCase() ? gold : txt)),
                      ),
                    )),
                ]),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PressFx(child: GestureDetector(
                onTap: _go,
                child: Container(
                  height: 58,
                  width: double.infinity,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(20)),
                  child: Text('START WORKOUT', style: TextStyle(fontFamily: 'Oswald', fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: 1.8, color: Color(0xFF1C1500))),
                ),
              )),
              TextButton(onPressed: () => Navigator.of(context).pop(null), child: Text('Cancel', style: TextStyle(color: dim, fontSize: 14))),
            ]),
          ),
        ]),
      ),
    );
  }
}

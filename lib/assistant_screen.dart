import 'package:flutter/material.dart';

import 'ai.dart';
import 'models.dart';
import 'theme.dart';

class _Msg {
  _Msg(this.mine, this.text);
  final bool mine;
  String text;
}

/// Log Assistant. Asks the same AI the web app uses. It answers questions. It does not change your workout.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key, required this.data});
  final UserData data;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final msgs = <_Msg>[_Msg(false, 'Ask me about an exercise, your training, or how to log.')];
  final ctl = TextEditingController();
  final scroll = ScrollController();
  bool busy = false;

  Future<void> _send() async {
    final t = ctl.text.trim();
    if (t.isEmpty || busy) return;
    final recent = msgs.skip(1).toList();
    final last10 = recent.length > 10 ? recent.sublist(recent.length - 10) : recent;
    ctl.clear();
    setState(() {
      msgs.add(_Msg(true, t));
      busy = true;
    });
    _down();
    final s = widget.data.active;
    final context0 = {
      'loggedExercises': s == null
          ? <String>[]
          : [
              for (final e in s.exercises)
                e.cardio ? '${e.name}: ${e.cardioCount} cardio entries' : '${e.name}: ${e.sets.isEmpty ? 'no sets yet' : e.sets.map((x) => '${widget.data.w(x.kg)}${widget.data.unit}x${x.reps}').join(', ')}'
            ],
      'sessionName': s?.name ?? '',
      'unit': widget.data.unit,
      'recentMessages': [for (final m in last10) {'role': m.mine ? 'user' : 'model', 'text': m.text}],
      'rememberedNotes': <String>[],
      'currentTab': 'log',
    };
    String reply;
    try {
      final r = await callFn('chatAssistant', {'message': t, 'context': context0});
      reply = '${r['reply'] ?? 'Got it.'}';
    } catch (e) {
      reply = fnError(e);
    }
    if (!mounted) return;
    setState(() {
      msgs.add(_Msg(false, reply));
      busy = false;
    });
    _down();
  }

  void _down() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: bg, elevation: 0, title: const Text('LOG ASSISTANT', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: .5))),
      body: Column(children: [
        Expanded(
          child: ListView(controller: scroll, padding: const EdgeInsets.all(14), children: [
            for (final m in msgs)
              Align(
                alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
                  decoration: BoxDecoration(color: m.mine ? gold : panel, borderRadius: BorderRadius.circular(16), border: m.mine ? null : Border.all(color: line)),
                  child: Text(m.text, style: TextStyle(color: m.mine ? Colors.black : Colors.white, height: 1.35)),
                ),
              ),
            if (busy) const Padding(padding: EdgeInsets.all(8), child: Text('Thinking…', style: TextStyle(color: dim))),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(12, 6, 12, 10 + MediaQuery.of(context).viewInsets.bottom),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: ctl,
                  onSubmitted: (_) => _send(),
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(hintText: 'Ask something', filled: true, fillColor: panel2, border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none)),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(onPressed: busy ? null : _send, style: IconButton.styleFrom(backgroundColor: gold, foregroundColor: Colors.black), icon: const Icon(Icons.arrow_upward)),
            ]),
          ),
        ),
      ]),
    );
  }
}

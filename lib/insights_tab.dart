import 'package:flutter/material.dart';

import 'insight_screen.dart';
import 'models.dart';
import 'progress_screen.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

/// Which part of the Insights tab is showing. The tour and the assistant set it too.
class InsightsCtl {
  static final seg = ValueNotifier<String>('Body');

  /// Set by the shell: the buttons on the empty pages.
  static VoidCallback? addCardio, browse;
}

/// The old Insight and Progress tabs in one: Body | Strength | Cardio | Steps.
class InsightsTab extends StatelessWidget {
  InsightsTab({super.key, required this.data, required this.uid, required this.onData, this.onStart, this.onPro});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final VoidCallback? onStart;
  final VoidCallback? onPro;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: InsightsCtl.seg,
      builder: (context, picked, _) {
        final kinds = <String>['Body', 'Strength', 'Cardio', if (StepsCtl.I.supported) 'Steps'];
        final sel = kinds.contains(picked) ? picked : 'Strength';
        return Column(children: [
          Rise(0, child: Container(
            margin: EdgeInsets.fromLTRB(20, 6, 20, 0),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: line))),
            child: Row(children: [
              for (final k in kinds)
                PressFx(child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => InsightsCtl.seg.value = k,
                  child: Container(
                    height: 46,
                    margin: EdgeInsets.only(right: 24),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: sel == k ? gold : Colors.transparent, width: 3))),
                    child: Text(k, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: sel == k ? txt : dim)),
                  ),
                )),
            ]),
          )),
          Expanded(
            child: Rise(1, child: IndexedStack(index: sel == 'Body' ? 0 : 1, children: [
              InsightScreen(data: data, uid: uid, onData: onData),
              ProgressScreen(
                data: data,
                uid: uid,
                onData: onData,
                onStart: onStart,
                onPro: onPro,
                kind: sel == 'Body' ? 'Strength' : sel,
                onKind: (k) => InsightsCtl.seg.value = k,
              ),
            ])),
          ),
        ]);
      },
    );
  }
}

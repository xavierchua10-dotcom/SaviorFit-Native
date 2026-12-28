import 'package:flutter/material.dart';

import 'cardio_progress.dart';
import 'insight_screen.dart';
import 'models.dart';
import 'progress_screen.dart';
import 'steps.dart';
import 'theme.dart';
import 'widgets.dart';

/// Which part of the Insights tab is showing. The tour and the assistant set it too.
class InsightsCtl {
  static final seg = ValueNotifier<String>('Body');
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
        final kinds = <String>['Body', 'Strength', if (hasCardioHistory(data)) 'Cardio', if (StepsCtl.I.supported) 'Steps'];
        final sel = kinds.contains(picked) ? picked : 'Strength';
        return Column(children: [
          Rise(0, child: Container(
            margin: EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: EdgeInsets.all(3),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              for (final k in kinds)
                Expanded(
                  child: PressFx(child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => InsightsCtl.seg.value = k,
                    child: Container(
                      padding: EdgeInsets.symmetric(vertical: 9),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: sel == k ? panel3 : Colors.transparent, borderRadius: BorderRadius.circular(15)),
                      child: Text(k, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: sel == k ? txt : dim)),
                    ),
                  )),
                ),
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

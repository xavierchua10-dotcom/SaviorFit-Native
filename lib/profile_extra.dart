import 'package:flutter/material.dart';

import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';
import 'brief.dart';

/// Preset profile icons, same shapes as the web app.
const avatarOrder = ['dumbbell', 'flame', 'bolt', 'target', 'crown', 'mountain'];
const _avatarShapes = {
  'dumbbell': '<rect x="1" y="9" width="3" height="6" rx="1"/><rect x="4.5" y="7" width="2.5" height="10" rx="1"/><rect x="17" y="7" width="2.5" height="10" rx="1"/><rect x="20" y="9" width="3" height="6" rx="1"/><rect x="7" y="10.75" width="10" height="2.5" rx="1"/>',
  'flame': '<path d="M12 2c2.5 3 5 6.5 5 10a5 5 0 0 1-10 0c0-1.8.9-3.2 2-4.3-.1 1.6.7 2.3 1.5 2.3.9 0 1.5-.7 1.5-1.6 0-1.4-1-2.3 0-6.4z"/>',
  'bolt': '<path d="M13 2 4 14h6l-1 8 9-12h-6l1-8z"/>',
  'target': '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="2.4"/><circle cx="12" cy="12" r="4.2" fill="currentColor"/>',
  'crown': '<path d="M3 8l4 3 5-6 5 6 4-3-2 10H5L3 8z"/>',
  'mountain': '<path d="M3 18l6-10 4 6 2-3 6 7H3z"/>',
  'guest': '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-4.42 3.58-8 8-8s8 3.58 8 8z"/>',
};

String avatarSvgFor(String? key) => '<svg viewBox="0 0 24 24" fill="currentColor">${_avatarShapes[key] ?? _avatarShapes['dumbbell']!}</svg>';

class AvatarBadge extends StatelessWidget {
  AvatarBadge(this.key2, {super.key, this.size = 40, this.bare = false});
  final String? key2;
  final double size;
  final bool bare;
  @override
  Widget build(BuildContext context) => bare ? Svg(avatarSvgFor(key2), size: size, color: Color(0xFFF4F1EA)) : Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: gold.withOpacity(.14), border: Border.all(color: gold.withOpacity(.5))),
        child: Svg(avatarSvgFor(key2), size: size * .55, color: gold),
      );
}

Future<void> pickAvatar(BuildContext context, UserData data, String uid, void Function(UserData) onData) async {
  var cur = data.rawSettings['avatar'] is String ? data.rawSettings['avatar'] as String : 'dumbbell';
  final res = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('PROFILE ICON', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
          SizedBox(height: 4),
          Text('Choose how your account appears', style: TextStyle(fontSize: 12.5, color: dim)),
          SizedBox(height: 16),
          Wrap(spacing: 16, runSpacing: 16, children: [
            for (final k in avatarOrder)
              PressFx(child: GestureDetector(
                onTap: () => Navigator.pop(ctx, k),
                child: Container(
                  padding: EdgeInsets.all(3),
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: k == cur ? gold : Colors.transparent, width: 2)),
                  child: AvatarBadge(k, size: 56),
                ),
              )),
          ]),
        ]),
      ),
    ),
  );
  if (res == null) return;
  onData(data.copyWith(settingsPatch: {'avatar': res}));
  try {
    await Repo(uid).setSetting('avatar', res);
  } catch (_) {}
}

/// "Edit profile": bodyweight, experience and training goal. Same fields as the web app.
Future<void> editProfileSheet(BuildContext context, UserData data, String uid, void Function(UserData) onData, VoidCallback onReload) async {
  final bwv = data.rawSettings['bodyweightKg'];
  final c = TextEditingController(text: bwv is num && bwv > 0 ? data.w(bwv.toDouble()) : '');
  String goal = '${data.rawSettings['goal'] ?? 'hypertrophy'}';
  String? exp = data.rawSettings['experienceLevel'] is String ? data.rawSettings['experienceLevel'] as String : null;
  const goals = [('strength', 'Strength', 'Max power', '1–5 reps'), ('hypertrophy', 'Hypertrophy', 'Muscle size', '8–12 reps'), ('endurance', 'Endurance', 'Stamina', '15+ reps')];
  const levels = [('beginner', 'Beginner'), ('intermediate', 'Intermediate'), ('advanced', 'Advanced')];
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: panel,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('EDIT PROFILE', style: TextStyle(fontFamily: 'Oswald', fontSize: 18, fontWeight: FontWeight.w600, color: txt)),
              SizedBox(height: 4),
              Text('Powers real load tracking for bodyweight exercises and shapes how Pro Tips suggests your next set.', style: TextStyle(fontSize: 12.5, color: dim, height: 1.4)),
              SizedBox(height: 16),
              Text('YOUR BODYWEIGHT', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
              TextField(controller: c, keyboardType: TextInputType.numberWithOptions(decimal: true), style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w600, color: txt), decoration: InputDecoration(hintText: '—', suffixText: data.unit.toUpperCase())),
              SizedBox(height: 16),
              Text('EXPERIENCE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
              SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (final l in levels)
                  ChoiceChip(label: Text(l.$2), selected: exp == l.$1, selectedColor: gold, backgroundColor: panel2, labelStyle: TextStyle(fontWeight: FontWeight.w700, color: exp == l.$1 ? Color(0xFF1A1300) : dim), onSelected: (_) => set(() => exp = l.$1)),
              ]),
              SizedBox(height: 16),
              Text('TRAINING GOAL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: faint)),
              SizedBox(height: 8),
              for (final g in goals)
                PressFx(child: GestureDetector(
                  onTap: () => set(() => goal = g.$1),
                  child: Container(
                    margin: EdgeInsets.only(bottom: 8),
                    padding: EdgeInsets.all(14),
                    decoration: BoxDecoration(color: goal == g.$1 ? gold.withOpacity(.12) : panel2, borderRadius: BorderRadius.circular(14), border: Border.all(color: goal == g.$1 ? gold : line)),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(g.$2, style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w600, color: txt)), Text(g.$3, style: TextStyle(fontSize: 12, color: dim))])),
                      Text(g.$4, style: TextStyle(fontFamily: 'JBMono', fontSize: 11, color: gold)),
                    ]),
                  ),
                )),
              SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: PressFx(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: Color(0xFF1A1300), padding: EdgeInsets.symmetric(vertical: 14)), onPressed: () => Navigator.pop(ctx, true), child: Text('Confirm'))),
              ),
            ]),
          ),
        ),
      ),
    ),
  );
  if (ok != true) return;
  final v = double.tryParse(c.text.trim().replaceAll(',', '.'));
  final kv = <String, dynamic>{'goal': goal};
  if (exp != null) kv['experienceLevel'] = exp;
  if (v == null || v <= 0) {
    kv['bodyweightKg'] = null;
  } else {
    kv['bodyweightKg'] = (((v / data.factor).clamp(20, 400).toDouble()) * 100).round() / 100;
  }
  try {
    await Repo(uid).setSettings(kv);
    onData(data.copyWith(settingsPatch: kv));
    Brief.log(kv['bodyweightKg'] == null ? 'Bodyweight cleared' : 'Bodyweight set to ${data.w((kv['bodyweightKg'] as num).toDouble())} ${data.unit}', 'Settings');
    onReload();
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save. Check your internet.')));
  }
}

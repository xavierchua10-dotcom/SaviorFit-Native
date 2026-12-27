import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

const devEmail = 'xavierchua10@gmail.com';
const priceMonthly = 4.99;
const priceAnnual = 34.99;
const skuMonthly = 'pro_monthly';
const skuAnnual = 'pro_annual';

int? _ms(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  if (v is Timestamp) return v.millisecondsSinceEpoch;
  return DateTime.tryParse('$v')?.millisecondsSinceEpoch;
}

/// Same rules as the web app: dev email, running trial, or a paid plan that has not ended.
extension ProInfo on UserData {
  bool get isGuest => FirebaseAuth.instance.currentUser?.isAnonymous ?? false;
  bool get isDev => email.trim().toLowerCase() == devEmail;
  int? get trialEnd => _ms(rawDoc['trialEndDate']);
  int? get trialStart => _ms(rawDoc['trialStartDate']);
  bool get trialActive => (trialEnd ?? 0) > DateTime.now().millisecondsSinceEpoch;
  Map get _sub => rawDoc['subscription'] is Map ? rawDoc['subscription'] as Map : const {};
  int? get paidEnd => _ms(_sub['currentPeriodEnd']);
  bool get paidActive => (paidEnd ?? 0) > DateTime.now().millisecondsSinceEpoch;
  bool get isPro => !isGuest && (isDev || trialActive || paidActive);
  bool get trialAvailable => !isGuest && !isDev && trialStart == null;
  String get planLabel {
    if (isDev) return 'Developer — permanent Pro';
    if (paidActive) {
      final p = _sub['plan'];
      final d = DateTime.fromMillisecondsSinceEpoch(paidEnd!);
      return '${p == 'annual' ? 'Annual' : (p == 'custom' ? 'Pro access' : 'Monthly')} plan · until ${d.day}/${d.month}/${d.year}';
    }
    if (trialActive) {
      final left = ((trialEnd! - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil();
      return 'Free trial · $left day${left == 1 ? '' : 's'} left';
    }
    return 'Basic';
  }
}

/// Catches purchases that finish while the Pro screen is closed (slow payments, or the app was shut),
/// so nobody pays without getting Pro. Play refunds a purchase that stays unconfirmed for 3 days.
class PlayBilling {
  static bool screenOpen = false; // the Pro screen handles purchases itself while it is open
  static StreamSubscription<List<PurchaseDetails>>? _sub;

  static Future<void> watch({required bool askPlay, required Future<void> Function() onPro}) async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || u.isAnonymous) return;
    try {
      final iap = InAppPurchase.instance;
      if (!await iap.isAvailable()) return;
      await _sub?.cancel();
      _sub = iap.purchaseStream.listen((list) async {
        if (screenOpen || FirebaseAuth.instance.currentUser?.uid != u.uid) return;
        for (final p in list) {
          if (p.status != PurchaseStatus.purchased && p.status != PurchaseStatus.restored) continue;
          try {
            var confirmed = false;
            try {
              final res = await FirebaseFunctions.instance.httpsCallable('verifyPlayPurchase').call({'sku': p.productID, 'purchaseToken': p.verificationData.serverVerificationData});
              confirmed = res.data is Map && (res.data as Map)['ok'] == true;
              if (confirmed) await onPro();
            } on FirebaseFunctionsException catch (e) {
              if (e.code == 'already-exists') confirmed = true;
            }
            if (confirmed && p.pendingCompletePurchase) await iap.completePurchase(p);
          } catch (_) {} // tried again next time the app opens
        }
      }, onError: (_) {});
      if (askPlay) await iap.restorePurchases();
    } catch (_) {}
  }
}

/// Opens the Pro screen. Returns after it closes.
Future<String?> openPricing(BuildContext context, UserData data, String uid, void Function(UserData) onData, Future<void> Function() onReload) =>
    Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => PricingScreen(data: data, uid: uid, onData: onData, onReload: onReload)));

class PricingScreen extends StatefulWidget {
  PricingScreen({super.key, required this.data, required this.uid, required this.onData, required this.onReload});
  final UserData data;
  final String uid;
  final void Function(UserData) onData;
  final Future<void> Function() onReload;
  @override
  State<PricingScreen> createState() => _PricingState();
}

class _PricingState extends State<PricingScreen> {
  late UserData data = widget.data;
  String plan = 'annual';
  bool busy = false, confirmTrial = false, billing = false;
  String? msg;
  final Map<String, ProductDetails> products = {};
  StreamSubscription<List<PurchaseDetails>>? sub;

  @override
  void initState() {
    super.initState();
    PlayBilling.screenOpen = true;
    _initBilling();
  }

  @override
  void dispose() {
    sub?.cancel();
    PlayBilling.screenOpen = false;
    super.dispose();
  }

  Future<void> _initBilling() async {
    try {
      final iap = InAppPurchase.instance;
      billing = await iap.isAvailable();
      if (!billing) {
        if (mounted) setState(() {});
        return;
      }
      sub = iap.purchaseStream.listen(_onPurchases, onError: (_) {});
      final r = await iap.queryProductDetails({skuMonthly, skuAnnual});
      for (final p in r.productDetails) {
        products[p.id] = p;
      }
      if (r.productDetails.isEmpty) msg = 'Play prices are not set up yet. The prices shown are the standard ones.';
    } catch (_) {
      billing = false;
    }
    if (mounted) setState(() {});
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.status == PurchaseStatus.purchased || p.status == PurchaseStatus.restored) {
        var confirmed = false; // only tell Google "done" once our server has the purchase (or knows it is linked elsewhere)
        try {
          final res = await FirebaseFunctions.instance.httpsCallable('verifyPlayPurchase').call({'sku': p.productID, 'purchaseToken': p.verificationData.serverVerificationData});
          final ok = res.data is Map && (res.data as Map)['ok'] == true;
          if (ok) {
            confirmed = true;
            // show Pro on this screen at once: it holds its own copy of the account, so patch that copy with what the server just saved
            final s = (res.data as Map)['subscription'];
            if (s is Map && mounted) {
              data = data.copyWith(docPatch: {'subscription': Map<String, dynamic>.from(s)});
              widget.onData(data);
              setState(() {});
            }
            try {
              await widget.onReload();
            } catch (_) {}
            _snack('Welcome to Pro!');
          } else {
            _snack('Purchase done but activation failed. Contact support.');
          }
        } on FirebaseFunctionsException catch (e) {
          if (e.code == 'already-exists') confirmed = true;
          _snack(e.code == 'already-exists' ? 'This Google Play subscription is linked to another SaviorFit account.' : 'Could not verify the purchase. Contact support if you were charged.');
        } catch (_) {
          _snack('Could not verify the purchase. Contact support if you were charged.');
        }
        if (confirmed && p.pendingCompletePurchase) await InAppPurchase.instance.completePurchase(p);
      } else if (p.status == PurchaseStatus.error) {
        _snack('Play purchase failed. Try again.');
      }
    }
    if (mounted) setState(() => busy = false);
  }

  void _snack(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<void> _refresh() async {
    await widget.onReload();
  }

  Future<void> _startTrial() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null || busy) return;
    setState(() => busy = true);
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final end = now + 30 * 86400000;
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      batch.set(db.collection('users').doc(u.uid), {'trialStartDate': now, 'trialEndDate': end, 'updatedAt': now}, SetOptions(merge: true));
      batch.set(db.collection('trialClaims').doc(u.uid), {'claimedAt': now});
      final ek = (u.email ?? '').trim().toLowerCase();
      if (ek.isNotEmpty) batch.set(db.collection('trialClaimsByEmail').doc(ek), {'claimedAt': now});
      await batch.commit();
      data = data.copyWith(docPatch: {'trialStartDate': now, 'trialEndDate': end});
      widget.onData(data);
      confirmTrial = false;
      _snack('Free trial started. 30 days of Pro unlocked.');
      unawaited(FirebaseFunctions.instance.httpsCallable('sendTrialEmail').call().then((_) {}, onError: (_) {}));
    } on FirebaseException catch (e) {
      _snack(e.code == 'permission-denied' ? 'This free trial was already used.' : 'Could not start the trial. Check your internet.');
    } catch (_) {
      _snack('Could not start the trial. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _buy() async {
    final p = products[plan == 'annual' ? skuAnnual : skuMonthly];
    if (p == null) {
      _snack(billing ? 'This plan is not available in Play yet.' : 'Play Billing is not available on this phone.');
      return;
    }
    setState(() => busy = true);
    try {
      await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
    } catch (_) {
      _snack('Could not start the Play purchase.');
      if (mounted) setState(() => busy = false);
    }
    Timer(Duration(seconds: 20), () {
      if (mounted && busy) setState(() => busy = false);
    });
  }

  Future<void> _restore() async {
    try {
      await InAppPurchase.instance.restorePurchases();
      _snack('Checking Google Play…');
    } catch (_) {
      _snack('Could not reach Google Play.');
    }
  }

  Future<void> _manage() async {
    final sku = data._sub['plan'] == 'annual' ? skuAnnual : skuMonthly;
    if (data._sub['source'] == 'play') {
      await launchUrl(Uri.parse('https://play.google.com/store/account/subscriptions?sku=$sku&package=com.saviorfitlogger.app'), mode: LaunchMode.externalApplication);
      return;
    }
    try {
      final res = await FirebaseFunctions.instance.httpsCallable('createPortalSession').call({'returnUrl': 'https://saviorfit.app'});
      final url = res.data is Map ? (res.data as Map)['url'] : null;
      if (url != null) await launchUrl(Uri.parse('$url'), mode: LaunchMode.externalApplication);
    } catch (_) {
      _snack('Could not open subscription management.');
    }
  }

  String _price(String sku, double fallback, String per) {
    final p = products[sku];
    return p != null ? p.price : '\$${fallback.toStringAsFixed(2)}';
  }

  Widget _feat(String t, String s) => Padding(
        padding: EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.check_circle, color: gold, size: 20),
          SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: txt)),
            Text(s, style: TextStyle(fontSize: 12.5, color: dim, height: 1.35)),
          ])),
        ]),
      );

  Widget _planCard(String key, String name, String price, String sub, {String? tag}) {
    final on = plan == key;
    return Expanded(
      child: PressFx(child: GestureDetector(
        onTap: () => setState(() => plan = key),
        child: Container(
          padding: EdgeInsets.fromLTRB(12, 14, 12, 14),
          decoration: BoxDecoration(color: on ? gold.withOpacity(.12) : panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? gold : line, width: on ? 2 : 1)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (tag != null) Container(margin: EdgeInsets.only(bottom: 6), padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: gold, borderRadius: BorderRadius.circular(99)), child: Text(tag, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: ink))) else SizedBox(height: 24),
            Text(name, style: TextStyle(fontSize: 12, color: dim, fontWeight: FontWeight.w600)),
            SizedBox(height: 2),
            Text(price, style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
            SizedBox(height: 2),
            Text(sub, style: TextStyle(fontSize: 11, color: dim)),
          ]),
        ),
      )),
    );
  }

  Widget _cta(String t, VoidCallback? f, {String? small}) => PressFx(child: GestureDetector(
        onTap: busy ? null : f,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(color: busy ? panel3 : gold, borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(t, style: TextStyle(fontFamily: 'Oswald', fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 1.5, color: ink)),
            if (small != null) Padding(padding: EdgeInsets.only(top: 2), child: Text(small, style: TextStyle(fontSize: 11, color: ink.withOpacity(.75)))),
          ]),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    // re-read the doc after reloads
    final d = data;
    Widget body;
    if (d.isGuest) {
      body = Column(children: [
        SizedBox(height: 30),
        Icon(Icons.lock_outline, size: 54, color: gold),
        SizedBox(height: 14),
        Text('Sign up to go Pro', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
        SizedBox(height: 8),
        Text('Guest data does not hold a subscription. Make a free account first. Your guest data moves with you.', textAlign: TextAlign.center, style: TextStyle(color: dim, height: 1.4)),
        SizedBox(height: 24),
        _cta('SIGN UP / LOG IN', () {
          Navigator.pop(context, 'signup');
        }),
      ]);
    } else if (d.isDev) {
      body = Column(children: [
        SizedBox(height: 30),
        Icon(Icons.verified, size: 54, color: gold),
        SizedBox(height: 14),
        Text('You are on the house', style: TextStyle(fontFamily: 'Oswald', fontSize: 24, fontWeight: FontWeight.w700, color: txt)),
        SizedBox(height: 8),
        Text('Developer account. Permanent Pro, no payment needed.', textAlign: TextAlign.center, style: TextStyle(color: dim)),
      ]);
    } else if (d.isPro) {
      body = Column(children: [
        Container(
          width: double.infinity,
          padding: EdgeInsets.all(18),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(20), border: Border.all(color: gold.withOpacity(.5))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('PRO MEMBER', style: TextStyle(fontFamily: 'JBMono', fontSize: 11, letterSpacing: 1.5, color: gold, fontWeight: FontWeight.w700)),
            SizedBox(height: 8),
            Text(d.email, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: txt)),
            SizedBox(height: 4),
            Text(d.planLabel, style: TextStyle(color: dim)),
          ]),
        ),
        SizedBox(height: 18),
        if (d.paidActive) _cta('MANAGE SUBSCRIPTION', _manage),
        if (!d.paidActive && billing) ...[
          SizedBox(height: 4),
          Row(children: [
            _planCard('monthly', 'Monthly', _price(skuMonthly, priceMonthly, '/mo'), 'Cancel anytime'),
            SizedBox(width: 10),
            _planCard('annual', 'Annual', _price(skuAnnual, priceAnnual, '/yr'), '5 months free', tag: 'SAVE ~42%'),
          ]),
          SizedBox(height: 12),
          _cta('SUBSCRIBE NOW', _buy),
        ],
      ]);
    } else {
      final trial = d.trialAvailable;
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Text('Lift smarter\nwith Pro', textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Oswald', fontSize: 30, fontWeight: FontWeight.w700, height: 1.1, color: txt))),
        SizedBox(height: 4),
        Center(child: Text('Everything in Basic, plus:', style: TextStyle(color: dim))),
        SizedBox(height: 18),
        _feat('Coach plan', 'A full workout built from your own numbers, then guided set by set'),
        _feat('Tips & Target', 'A clear goal for your next session, set 1 prefilled with your last best'),
        _feat('Full Progress', 'All-time charts, weekly and monthly views, weight trend'),
        _feat('AI Log Assistant', 'Ask your gym coach anything, any time'),
        _feat('7-day Brief', 'Keep your activity feed for 7 days, not 24 hours'),
        _feat('Pro PDF receipts', 'Modern layout with overload tips'),
        SizedBox(height: 8),
        Row(children: [
          _planCard('monthly', 'Monthly', _price(skuMonthly, priceMonthly, '/mo'), 'Cancel anytime'),
          SizedBox(width: 10),
          _planCard('annual', 'Annual', _price(skuAnnual, priceAnnual, '/yr'), '\$${(priceAnnual / 12).toStringAsFixed(2)}/mo · 5 months free', tag: 'SAVE ~42%'),
        ]),
        SizedBox(height: 14),
        if (trial && confirmTrial) ...[
          Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(color: panel2, borderRadius: BorderRadius.circular(16), border: Border.all(color: gold.withOpacity(.4))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Start your free trial?', style: TextStyle(fontWeight: FontWeight.w800, color: txt)),
              SizedBox(height: 4),
              Text('30 days of full Pro starts now. Once per account.', style: TextStyle(color: dim, fontSize: 13)),
              SizedBox(height: 12),
              Row(children: [
                Expanded(child: PressFx(child: OutlinedButton(onPressed: busy ? null : () => setState(() => confirmTrial = false), child: Text('Cancel')))),
                SizedBox(width: 10),
                Expanded(child: PressFx(child: FilledButton(onPressed: busy ? null : _startTrial, style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: ink), child: Text(busy ? 'Starting…' : 'Yes, start')))),
              ]),
            ]),
          ),
        ] else if (trial) ...[
          _cta('START 30-DAY FREE TRIAL', () => setState(() => confirmTrial = true), small: 'No card needed'),
          SizedBox(height: 10),
          if (billing) _ghost('Or subscribe — ${plan == 'annual' ? _price(skuAnnual, priceAnnual, '/yr') + '/yr' : _price(skuMonthly, priceMonthly, '/mo') + '/mo'}', _buy),
        ] else
          _cta('SUBSCRIBE — ${plan == 'annual' ? _price(skuAnnual, priceAnnual, '/yr') + '/yr' : _price(skuMonthly, priceMonthly, '/mo') + '/mo'}', _buy),
        if (!billing) Padding(padding: EdgeInsets.only(top: 10), child: Text('Subscriptions use Google Play Billing. Not available on this phone or build yet.', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: dim))),
        if (msg != null) Padding(padding: EdgeInsets.only(top: 8), child: Text(msg!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: dim))),
        SizedBox(height: 6),
        if (billing) Center(child: PressFx(child: TextButton(onPressed: _restore, child: Text('Restore purchases', style: TextStyle(color: dim))))),
        Text('Secure checkout via Google Play. Manage or cancel anytime.', textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: faint)),
      ]);
    }
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, leading: PressFx(child: IconButton(icon: Icon(Icons.close, color: txt), onPressed: () => Navigator.pop(context))), title: Text('SaviorFit Pro', style: TextStyle(fontFamily: 'Oswald', fontWeight: FontWeight.w600, color: txt))),
      body: ListView(padding: EdgeInsets.fromLTRB(18, 4, 18, 40), children: [body]),
    );
  }

  Widget _ghost(String t, VoidCallback f) => PressFx(child: GestureDetector(onTap: busy ? null : f, child: Container(width: double.infinity, padding: EdgeInsets.symmetric(vertical: 12), alignment: Alignment.center, child: Text(t, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: dim)))));
}

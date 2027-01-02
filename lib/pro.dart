import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'pro_show.dart';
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
  bool busy = false, confirmTrial = false, billing = false, asked = false; // asked = Google Play has answered
  String? msg;
  final Map<String, ProductDetails> products = {};
  StreamSubscription<List<PurchaseDetails>>? sub;

  @override
  void initState() {
    super.initState();
    PlayBilling.screenOpen = true;
    _initBilling();
    // Google Play slow to answer: show the standard prices until it does
    Future<void>.delayed(const Duration(seconds: 6), () {
      if (mounted && !asked) setState(() => asked = true);
    });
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
        if (mounted) setState(() => asked = true);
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
    if (mounted) setState(() => asked = true);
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
    _snack('This plan was not bought through Google Play, so it cannot be changed here.');
  }

  String _price(String sku, double fallback) {
    final p = products[sku];
    return p != null ? p.price : (asked ? '\$${fallback.toStringAsFixed(2)}' : '…');
  }

  String get _payLine => plan == 'annual' ? '${_price(skuAnnual, priceAnnual)}/yr' : '${_price(skuMonthly, priceMonthly)}/mo';

  /// How much cheaper a year is, from the prices Google Play shows this person. 0 = do not say it.
  int get _yearOff {
    final y = products[skuAnnual], m = products[skuMonthly];
    final double a, b;
    if (y != null && m != null) {
      if (y.currencyCode != m.currencyCode) return 0;
      a = y.rawPrice;
      b = m.rawPrice;
    } else if (asked && products.isEmpty) {
      a = priceAnnual;
      b = priceMonthly;
    } else {
      return 0;
    }
    return b <= 0 || a <= 0 ? 0 : math.max(0, ((1 - a / (b * 12)) * 100).round());
  }

  Widget _planBtn(String key, String name, String price) {
    final on = plan == key;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: PressFx(child: GestureDetector(
          onTap: () => setState(() => plan = key),
          child: Container(
            padding: const EdgeInsets.fromLTRB(13, 9, 13, 9),
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: on ? gold : panel, width: 2)),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: TextStyle(fontSize: 13.5, height: 1.3, color: key == 'annual' ? goldTxt : dim)),
                Text(price, style: TextStyle(fontSize: 19, height: 1.25, fontWeight: FontWeight.w700, color: txt)),
              ]),
            ),
          ),
        )),
      ),
    );
  }

  Widget _plans() {
    final off = _yearOff;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(children: [
        _planBtn('annual', off > 0 ? 'Yearly, $off% off' : 'Yearly', _price(skuAnnual, priceAnnual)),
        const SizedBox(width: 8),
        _planBtn('monthly', 'Monthly', _price(skuMonthly, priceMonthly)),
      ]),
    );
  }

  Widget _list() {
    const all = ['Coach plan', 'Next-time tips', 'Ask your coach', 'Photo notes', 'Full charts', 'Unlimited routines', 'Weekly review', 'Workout recap', '7-day Brief', 'Pro PDF'];
    Widget cell(int i) => Expanded(
          child: i >= all.length
              ? const SizedBox.shrink()
              : Row(children: [
                  Icon(Icons.check_rounded, size: 17, color: okTxt),
                  const SizedBox(width: 7),
                  Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(all[i], style: TextStyle(fontSize: 14.5, color: txt)))),
                ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 12),
      decoration: cardDeco(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('All of this in Pro', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: txt)),
        const SizedBox(height: 7),
        for (int i = 0; i < all.length; i += 2) SizedBox(height: 33, child: Row(children: [cell(i), const SizedBox(width: 8), cell(i + 1)])),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    // re-read the doc after reloads
    final d = data;
    final member = d.isPro, trial = d.trialAvailable, canPay = !d.isGuest && !d.isDev && !d.paidActive;
    Widget note(String t) => Padding(padding: const EdgeInsets.only(top: 10), child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 1.4, color: dim)));
    List<Widget> foot = const [];
    if (d.isGuest) {
      foot = [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('Make a free account first. Your workouts move with you.', textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: dim))),
        TileBtn('Sign up / log in', onTap: () => Navigator.pop(context, 'signup')),
      ];
    } else if (d.paidActive && !d.isDev) {
      foot = [TileBtn('Manage subscription', onTap: _manage)];
    } else if (member && !d.isDev) {
      // on the free trial: can already subscribe
      if (billing) foot = [_plans(), TileBtn('Subscribe for $_payLine', onTap: busy ? null : _buy)];
    } else if (trial && confirmTrial) {
      foot = [
        Text('Start your free trial?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: txt)),
        const SizedBox(height: 3),
        Text('30 days of full Pro starts now. Once per account.', style: TextStyle(color: dim, fontSize: 14)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TileBtn('Cancel', card: true, padding: 12, onTap: busy ? null : () => setState(() => confirmTrial = false))),
          const SizedBox(width: 10),
          Expanded(child: TileBtn(busy ? 'Starting…' : 'Yes, start', padding: 12, onTap: busy ? null : _startTrial)),
        ]),
      ];
    } else if (trial) {
      foot = [
        _plans(),
        TileBtn('Start 30-day free trial', onTap: busy ? null : () => setState(() => confirmTrial = true)),
        SizedBox(
          height: 40,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(billing ? 'No card needed, or ' : 'No card needed', style: TextStyle(fontSize: 14, color: dim)),
            if (billing)
              Semantics(
                button: true,
                child: PressFx(child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: busy ? null : _buy,
                  child: SizedBox(height: 40, child: Center(child: Text('subscribe now', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: goldTxt)))),
                )),
              ),
          ]),
        ),
      ];
    } else if (!d.isDev) {
      foot = [_plans(), TileBtn('Subscribe for $_payLine', onTap: busy ? null : _buy)];
    }
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(backgroundColor: bg, elevation: 0, iconTheme: IconThemeData(color: txt), title: Text('SaviorFit Pro')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 2, 16, 18), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 4, 12),
          child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(member ? 'You have Pro' : 'Lift smarter with Pro', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.15, letterSpacing: -.3, color: txt))),
        ),
        if (member) Padding(padding: const EdgeInsets.fromLTRB(4, 0, 4, 14), child: Text(d.planLabel, style: TextStyle(fontSize: 15, color: dim))),
        ProShow(unit: d.unit),
        const SizedBox(height: 10),
        _list(),
        const SizedBox(height: 4),
        if (canPay) ...[
          note('Logging stays free and unlimited.\nPay and cancel in Google Play.'),
          if (asked && !billing) note('Google Play payment is not available on this phone or build yet.'),
          if (msg != null) note(msg!),
          if (billing) Center(child: PressFx(child: TextButton(onPressed: _restore, child: Text('Restore purchases', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: dim))))),
        ],
      ]),
      bottomNavigationBar: foot.isEmpty
          ? null
          : Material(
              color: bg,
              child: SafeArea(
                top: false,
                child: Padding(padding: EdgeInsets.fromLTRB(16, 10, 16, trial && !confirmTrial && !member ? 2 : 14), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: foot)),
              ),
            ),
    );
  }
}

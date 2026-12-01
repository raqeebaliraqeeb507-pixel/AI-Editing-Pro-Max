import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';

class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});
  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  Package? _monthly, _yearly;
  Package? _selected;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      if (AppConfig.revenueCatKey.isEmpty) throw Exception('Subscriptions are not configured in this build.');
      final offering = (await Purchases.getOfferings()).current;
      _monthly = offering?.monthly;
      _yearly = offering?.annual;
      _selected = _yearly ?? _monthly;
      if (_selected == null) throw Exception('No plans are available right now.');
    } catch (e) {
      _error = '$e'.replaceFirst('Exception: ', '');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _buy() async {
    final pkg = _selected;
    if (pkg == null) return;
    setState(() => _busy = true);
    try {
      final info = await Purchases.purchasePackage(pkg);
      if (info.entitlements.active.containsKey(AppConfig.vipEntitlement)) await _finish();
    } on PlatformException catch (e) {
      if (PurchasesErrorHelper.getErrorCode(e) != PurchasesErrorCode.purchaseCancelledError) {
        _snack('Purchase failed. You were not charged. Please try again.');
      }
    } catch (_) {
      _snack('Purchase failed. You were not charged. Please try again.');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _restore() async {
    setState(() => _busy = true);
    try {
      final info = await Purchases.restorePurchases();
      if (info.entitlements.active.containsKey(AppConfig.vipEntitlement)) {
        await _finish();
      } else {
        _snack('No active VIP subscription found for this account.');
      }
    } catch (_) {
      _snack('Could not restore purchases. Check your connection.');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// The server flips `is_vip` from the RevenueCat webhook; wait for it briefly.
  Future<void> _finish() async {
    for (var i = 0; i < 8; i++) {
      final q = await ref.read(quotaRepoProvider).fetchQuota();
      if (q.isVip) break;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    ref.invalidate(quotaProvider);
    _snack('Welcome to VIP. The watermark is gone.');
    if (mounted) Navigator.pop(context);
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  String? get _savings {
    final m = _monthly?.storeProduct.price, y = _yearly?.storeProduct.price;
    if (m == null || y == null || m <= 0) return null;
    final pct = ((1 - y / (m * 12)) * 100).round();
    return pct > 0 ? 'Save $pct%' : null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      OutlinedButton(onPressed: _load, child: const Text('Try again')),
                    ]),
                  ),
                )
              : ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
                  Text('Go VIP', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  const Text('Edit without limits.', style: TextStyle(color: Palette.muted)),
                  const SizedBox(height: 24),
                  const _Benefit(Icons.all_inclusive, 'Unlimited exports', 'Export as many videos as you like.'),
                  const _Benefit(Icons.water_drop_outlined, 'No watermark', 'Exports are clean: no "Raqeeb Edited Editors" mark.'),
                  const _Benefit(Icons.auto_awesome, 'Unlimited AI', 'Text to video, relighting, background removal and captions.'),
                  const _Benefit(Icons.lock_open, 'Every filter and effect', 'Unlock all premium looks.'),
                  const SizedBox(height: 24),
                  if (_yearly != null)
                    _PlanCard(pkg: _yearly!, title: 'Yearly', badge: _savings, selected: _selected == _yearly, onTap: () => setState(() => _selected = _yearly)),
                  if (_monthly != null)
                    _PlanCard(pkg: _monthly!, title: 'Monthly', selected: _selected == _monthly, onTap: () => setState(() => _selected = _monthly)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _buy,
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54), backgroundColor: Palette.amber, foregroundColor: Colors.black),
                    child: _busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text('Subscribe for ${_selected?.storeProduct.priceString ?? ''}'),
                  ),
                  TextButton(onPressed: _busy ? null : _restore, child: const Text('Restore purchases')),
                  const SizedBox(height: 8),
                  const Text(
                    'Payment is charged to your Google Play account. The subscription renews automatically '
                    'unless cancelled at least 24 hours before the period ends. Manage or cancel any time in Google Play > Subscriptions.',
                    style: TextStyle(color: Palette.muted, fontSize: 11, height: 1.4),
                  ),
                ]),
    );
  }
}

class _Benefit extends StatelessWidget {
  final IconData icon;
  final String title, sub;
  const _Benefit(this.icon, this.title, this.sub);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: Palette.amber, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(sub, style: const TextStyle(color: Palette.muted, fontSize: 13)),
            ]),
          ),
        ]),
      );
}

class _PlanCard extends StatelessWidget {
  final Package pkg;
  final String title;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;
  const _PlanCard({required this.pkg, required this.title, this.badge, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Palette.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: selected ? Palette.amber : Palette.line, width: selected ? 2 : 1),
            ),
            child: Row(children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off, color: selected ? Palette.amber : Palette.muted),
              const SizedBox(width: 12),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16))),
              if (badge != null)
                Container(
                  margin: const EdgeInsets.only(right: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Palette.amber, borderRadius: BorderRadius.circular(20)),
                  child: Text(badge!, style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w700)),
                ),
              Text(pkg.storeProduct.priceString, style: const TextStyle(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../common/design/brand.dart';

/// Wraps the whole app: when the phone loses Wi-Fi/mobile data a full "No internet connection" screen
/// covers everything, with Try again. It also closes by itself when the connection comes back. The app
/// stays alive underneath, so a running call or chat keeps reconnecting.
// ponytail: connectivity_plus sees the network link, not whether the internet actually answers
// (e.g. Wi-Fi with no internet). Add a reachability ping if that case matters.
class OfflineBanner extends StatefulWidget {
  final Widget child;
  const OfflineBanner({super.key, required this.child});

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  bool _offline = false;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    Connectivity().checkConnectivity().then(_update);
    _sub = Connectivity().onConnectivityChanged.listen(_update);
  }

  void _update(List<ConnectivityResult> r) {
    final off = r.isEmpty || r.every((x) => x == ConnectivityResult.none);
    if (mounted && off != _offline) setState(() => _offline = off);
  }

  Future<void> _retry() async {
    setState(() => _checking = true);
    final r = await Connectivity().checkConnectivity();
    await Future<void>.delayed(const Duration(milliseconds: 600)); // let the spinner be seen
    if (!mounted) return;
    setState(() => _checking = false);
    _update(r);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        if (_offline)
          Positioned.fill(
            child: Material(
              color: B.bg,
              child: SafeArea(
                child: Semantics(
                  liveRegion: true,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            color: B.red50,
                            shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: B.red.withValues(alpha: 0.06), spreadRadius: 14)],
                          ),
                          child: const Icon(Icons.wifi_off_rounded, size: 48, color: B.red),
                        ),
                        const SizedBox(height: 28),
                        const Text('No internet connection',
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: B.ink)),
                        const SizedBox(height: 8),
                        const Text('Check your Wi-Fi or mobile data, then try again.',
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 14.5, color: B.mute, height: 1.4)),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: _checking ? null : _retry,
                            style: FilledButton.styleFrom(
                              backgroundColor: B.red,
                              disabledBackgroundColor: B.red.withValues(alpha: 0.7),
                              foregroundColor: Colors.white,
                              disabledForegroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            icon: _checking
                                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                                : const Icon(Icons.refresh_rounded, size: 20),
                            label: Text(_checking ? 'Checking…' : 'Try again'),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text("We'll also reconnect on our own as soon as you're back online.",
                            textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: B.mute)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]);
}

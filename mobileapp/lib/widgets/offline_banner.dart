import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../common/design/brand.dart';

/// Wraps the whole app: a red "No internet connection" pop-up slides in at the top as soon as the phone
/// loses Wi-Fi/mobile data, stays until it's back, then shows "Back online" for a moment.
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
  Timer? _hide;
  bool _offline = false;
  bool _backOnline = false;

  @override
  void initState() {
    super.initState();
    Connectivity().checkConnectivity().then(_update);
    _sub = Connectivity().onConnectivityChanged.listen(_update);
  }

  void _update(List<ConnectivityResult> r) {
    final off = r.isEmpty || r.every((x) => x == ConnectivityResult.none);
    if (!mounted || off == _offline) return;
    _hide?.cancel();
    setState(() {
      _backOnline = _offline && !off; // only after an outage, not at app start
      _offline = off;
    });
    if (_backOnline) _hide = Timer(const Duration(seconds: 2), () => mounted ? setState(() => _backOnline = false) : null);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final show = _offline || _backOnline;
    return Stack(
      children: [
        widget.child,
        Positioned(
          left: 12,
          right: 12,
          top: 0,
          child: SafeArea(
            child: AnimatedSlide(
              offset: show ? Offset.zero : const Offset(0, -2),
              duration: const Duration(milliseconds: 250),
              child: AnimatedOpacity(
                opacity: show ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: Semantics(
                  liveRegion: true,
                  child: Material(
                    color: _offline ? B.red : B.success,
                    elevation: 6,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      child: Row(children: [
                        Icon(_offline ? Icons.wifi_off_rounded : Icons.wifi_rounded, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _offline ? 'No internet connection. Check your Wi-Fi or mobile data.' : 'Back online',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13.5),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

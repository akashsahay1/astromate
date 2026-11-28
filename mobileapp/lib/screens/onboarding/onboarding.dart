import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../common/constants/app_strings.dart';
import '../../common/design/am_widgets.dart';
import '../../common/design/brand.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  late PageController _pageController;
  int _currentPage = 0;

  // Title texts for each slide
  final List<String> _titles = [
    'Guidance from verified astrologers',
    'Chat or call, one on one',
    'Easy and secure payments',
  ];

  // Description texts for each slide
  final List<String> _descriptions = [
    'Chat, call or video-call experts who are checked by our team, any time of day.',
    'Talk privately with the astrologer you choose. Your chats stay between the two of you.',
    'Add money to your wallet in a few taps. Payments go through a secure gateway.',
  ];

  // Lottie animation file paths
  final List<String> _animationPaths = [
    'assets/animations/intro1.json',
    'assets/animations/intro2.json',
    'assets/animations/intro3.json',
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: B.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _skipOnboarding,
                  child: Text(AppStrings.skip, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: B.mute)),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) => setState(() => _currentPage = index),
                itemCount: _titles.length,
                itemBuilder: (context, index) => _buildOnboardingSlide(index),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_titles.length, _buildPageIndicator),
            ),
            const SizedBox(height: 8),
            AmDock(children: [
              AmButton(_isLastPage ? 'Get started' : AppStrings.next, onPressed: _isLastPage ? _finishOnboarding : _nextPage),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildOnboardingSlide(int index) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Soft yellow ground behind the animation
          Flexible(
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 260),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                gradient: const RadialGradient(center: Alignment(0, -0.1), radius: 0.8, colors: [Color(0xFFFFE9A8), B.yellow50]),
              ),
              padding: const EdgeInsets.all(28),
              child: Lottie.asset(
                _animationPaths[index],
                fit: BoxFit.contain,
                repeat: true,
                animate: _currentPage == index, // Only animate current page
                frameRate: FrameRate(30), // Limit frame rate to reduce buffer usage
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            _titles[index],
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1.2, color: B.ink),
          ),
          const SizedBox(height: 8),
          Text(
            _descriptions[index],
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, color: B.mute, height: 1.5),
          ),
        ],
      ),
    );
  }

  Widget _buildPageIndicator(int index) {
    final on = _currentPage == index;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.symmetric(horizontal: 3),
      width: on ? 22 : 7,
      height: 7,
      decoration: BoxDecoration(color: on ? B.red : B.line, borderRadius: BorderRadius.circular(9)),
    );
  }

  bool get _isLastPage => _currentPage == _titles.length - 1;

  void _nextPage() {
    if (_currentPage < _titles.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _skipOnboarding() {
    _finishOnboarding();
  }

  void _finishOnboarding() async {
    // Mark onboarding as completed in shared preferences
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_completed', true);

    // Navigate to welcome screen
    // Note: Dependencies are already initialized in splash screen
    if (mounted) {
      Navigator.of(context).pushReplacementNamed('/welcome');
    }
  }
}
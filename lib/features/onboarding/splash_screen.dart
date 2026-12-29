import 'package:flutter/material.dart';
import 'package:mobo_projects/features/onboarding/get_started_carousal.dart';
import 'package:mobo_projects/app_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';

/// The opening screen shown while the app starts.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late VideoPlayerController _controller;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.asset(
      'assets/splashVideo/fleet_splash.mp4',
    )..addListener(_onVideoChanged);
    _play();
  }

  /// Starts the video. A device that can't play it goes straight on, or it
  /// would never leave this screen.
  Future<void> _play() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      setState(() {});
      await _controller.play();
    } catch (_) {
      _goNextOnce();
    }
  }

  void _onVideoChanged() {
    final video = _controller.value;
    final ended =
        video.isInitialized &&
        video.position >= video.duration &&
        !video.isPlaying;
    if (ended || video.hasError) _goNextOnce();
  }

  void _goNextOnce() {
    if (_navigated || !mounted) return;
    _navigated = true;
    goNext();
  }

  /// Opens the welcome screen on the first start, and the app otherwise.
  Future<void> goNext() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final bool hasSeenGetStarted = prefs.getBool('hasSeenGetStarted') ?? false;
    if (!hasSeenGetStarted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => GetStartedScreen()),
        (route) => false,
      );
    } else {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => AppEntry()),
        (route) => false,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _controller.value.isInitialized
          ? SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: _controller.value.size.width,
                  height: _controller.value.size.height,
                  child: VideoPlayer(_controller),
                ),
              ),
            )
          : const Center(),
    );
  }
}

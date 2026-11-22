import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import '../core/constants.dart';

class IntroScreen extends StatefulWidget {
  final Widget nextScreen;

  const IntroScreen({super.key, required this.nextScreen});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> with TickerProviderStateMixin {
  late VideoPlayerController _controller;
  bool _isInitialized = false;
  bool _hasError = false;
  bool _navigated = false;
  Timer? _fallbackTimer;

  // Animation controllers for cinematic presentation
  late AnimationController _entryController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _uiFadeAnimation;

  late AnimationController _ambientPulseController;
  late Animation<double> _ambientGlowAnimation;

  // Floating background ambient particles
  final List<_AmbientParticle> _particles = [];
  final int _particleCount = 14;

  @override
  void initState() {
    super.initState();
    _markIntroSeen();

    // 1. Entry Choreography Animation
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOutCubic),
    );

    _scaleAnimation = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(
        parent: _entryController,
        curve: const Interval(0.0, 0.85, curve: Curves.easeOutCubic),
      ),
    );

    _uiFadeAnimation = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.4, 1.0, curve: Curves.easeIn),
    );

    // 2. Soft Ambient Breathing Loop
    _ambientPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: true);

    _ambientGlowAnimation = Tween<double>(begin: 0.15, end: 0.35).animate(
      CurvedAnimation(
        parent: _ambientPulseController,
        curve: Curves.easeInOutSine,
      ),
    );

    // 3. Initialize particles
    final rng = math.Random();
    for (int i = 0; i < _particleCount; i++) {
      _particles.add(
        _AmbientParticle(
          x: rng.nextDouble(),
          y: rng.nextDouble(),
          radius: rng.nextDouble() * 2.5 + 1.0,
          speedY: rng.nextDouble() * 0.015 + 0.005,
          baseOpacity: rng.nextDouble() * 0.35 + 0.15,
        ),
      );
    }

    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      _controller = VideoPlayerController.asset(
        'assets/videos/intro_video.mp4',
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );

      await _controller.initialize();

      if (!mounted) return;

      // Pure muted audio, single playback cycle
      _controller.setLooping(false);
      _controller.setVolume(0.0);
      await _controller.play();

      _controller.addListener(_videoListener);

      setState(() {
        _isInitialized = true;
      });

      _entryController.forward();

      final duration = _controller.value.duration;
      final timeout = duration > Duration.zero
          ? duration + const Duration(milliseconds: 300)
          : const Duration(seconds: 8);

      _fallbackTimer = Timer(timeout, () {
        _transitionToNext();
      });
    } catch (e) {
      debugPrint('[IntroScreen] Video load error: $e');
      if (!mounted) return;
      setState(() {
        _hasError = true;
      });
      _fallbackTimer = Timer(const Duration(milliseconds: 1800), () {
        _transitionToNext();
      });
    }
  }

  void _videoListener() {
    if (!mounted || _navigated) return;

    final position = _controller.value.position;
    final duration = _controller.value.duration;

    if (duration > Duration.zero && position >= duration - const Duration(milliseconds: 200)) {
      _transitionToNext();
    }
  }

  Future<void> _markIntroSeen() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(AppConstants.introSeenKey, true);
    } catch (e) {
      debugPrint('[IntroScreen] Error saving intro seen flag: $e');
    }
  }

  void _transitionToNext() {
    if (_navigated || !mounted) return;
    _navigated = true;

    _markIntroSeen();
    _fallbackTimer?.cancel();
    _controller.removeListener(_videoListener);

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => widget.nextScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final scaleOut = Tween<double>(begin: 1.0, end: 1.04).animate(
            CurvedAnimation(
              parent: animation,
              curve: Curves.easeInOutCubic,
            ),
          );
          final fadeOut = CurvedAnimation(
            parent: animation,
            curve: Curves.easeInOutCubic,
          );
          return FadeTransition(
            opacity: fadeOut,
            child: ScaleTransition(
              scale: scaleOut,
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 750),
      ),
    );
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _entryController.dispose();
    _ambientPulseController.dispose();
    if (_isInitialized) {
      _controller.removeListener(_videoListener);
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final size = mediaQuery.size;

    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _transitionToNext,
        child: AnimatedBuilder(
          animation: Listenable.merge([_entryController, _ambientPulseController]),
          builder: (context, _) {
            // Update particle drift
            for (var p in _particles) {
              p.y -= p.speedY * 0.04;
              if (p.y < 0) p.y = 1.0;
            }

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Studio-Grade Multi-Stop Background matching video palette
                Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF6B7A83), // Slate top
                        Color(0xFF8697A1), // Neutral mid
                        Color(0xFFA6B4BC), // Soft lower mid
                        Color(0xFFB8C2C7), // Light slate base
                      ],
                      stops: [0.0, 0.35, 0.70, 1.0],
                    ),
                  ),
                ),

                // 2. Real-Time Ambient Blurred Video Projection
                if (_isInitialized && !_hasError)
                  Opacity(
                    opacity: 0.85,
                    child: Transform.scale(
                      scale: 1.45,
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
                        child: SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _controller.value.size.width > 0
                                  ? _controller.value.size.width
                                  : size.width,
                              height: _controller.value.size.height > 0
                                  ? _controller.value.size.height
                                  : size.height,
                              child: VideoPlayer(_controller),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 3. Central Ambient Radial Glow Orb
                Center(
                  child: Container(
                    width: size.width * 0.85,
                    height: size.width * 0.85,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: _ambientGlowAnimation.value),
                          const Color(0xFF90A4AE).withValues(alpha: _ambientGlowAnimation.value * 0.5),
                          Colors.transparent,
                        ],
                        stops: const [0.0, 0.5, 1.0],
                      ),
                    ),
                  ),
                ),

                // 4. Subtle Floating Light Particles Layer
                ..._particles.map((p) {
                  return Positioned(
                    left: p.x * size.width,
                    top: p.y * size.height,
                    child: Opacity(
                      opacity: p.baseOpacity * _fadeAnimation.value,
                      child: Container(
                        width: p.radius * 2,
                        height: p.radius * 2,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.6),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.white.withValues(alpha: 0.4),
                              blurRadius: 4,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),

                // 5. Main Hero Video Presentation (Feathered Edge Blend + Scale Entrance)
                if (_isInitialized && !_hasError)
                  Center(
                    child: ScaleTransition(
                      scale: _scaleAnimation,
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
                          child: ShaderMask(
                            shaderCallback: (Rect rect) {
                              return const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black,
                                  Colors.black,
                                  Colors.transparent,
                                ],
                                stops: [0.0, 0.04, 0.96, 1.0],
                              ).createShader(rect);
                            },
                            blendMode: BlendMode.dstIn,
                            child: ShaderMask(
                              shaderCallback: (Rect rect) {
                                return const LinearGradient(
                                  begin: Alignment.centerLeft,
                                  end: Alignment.centerRight,
                                  colors: [
                                    Colors.transparent,
                                    Colors.black,
                                    Colors.black,
                                    Colors.transparent,
                                  ],
                                  stops: [0.0, 0.03, 0.97, 1.0],
                                ).createShader(rect);
                              },
                              blendMode: BlendMode.dstIn,
                              child: AspectRatio(
                                aspectRatio: _controller.value.aspectRatio > 0
                                    ? _controller.value.aspectRatio
                                    : 720 / 1280,
                                child: VideoPlayer(_controller),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                // 6. Minimalist Platform Tagline (Bottom)
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FadeTransition(
                      opacity: _uiFadeAnimation,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'HELPING AID FOR NATURAL DISASTER',
                              style: GoogleFonts.inter(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 2.5,
                                color: const Color(0xFF1E293B).withValues(alpha: 0.6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            // Subtle luminous hairline indicator
                            Container(
                              width: 32,
                              height: 2,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(1),
                                gradient: LinearGradient(
                                  colors: [
                                    Colors.transparent,
                                    const Color(0xFF1E293B).withValues(alpha: 0.35),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AmbientParticle {
  double x;
  double y;
  final double radius;
  final double speedY;
  final double baseOpacity;

  _AmbientParticle({
    required this.x,
    required this.y,
    required this.radius,
    required this.speedY,
    required this.baseOpacity,
  });
}

import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/demo_flow.dart';
import '../../core/theme.dart';
import '../../data/demo_mode.dart';
import 'login_selection_screen.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _controller = PageController();
  int _currentPage = 0;
  Timer? _timer;

  final List<Map<String, String>> _slides = [
    {'title': 'Welcome to Teacher\'s Aid','desc': 'The ultimate offline-first workspace for Nigerian teachers.','image': 'assets/images/slide1.jpg'},
    {'title': 'AI-Powered Planning','desc': 'Generate NERDC-aligned lesson notes in seconds.','image': 'assets/images/slide2.jpg'},
    {'title': 'Never Lose a Score','desc': 'Automatic CA calculations and seamless result compilation.','image': 'assets/images/slide3.jpg'},
  ];

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_currentPage < _slides.length - 1) { _currentPage++; } else { _currentPage = 0; }
      if (_controller.hasClients) {
        _controller.animateToPage(_currentPage, duration: const Duration(milliseconds: 350), curve: Curves.easeInOut);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              onPageChanged: (int page) => setState(() => _currentPage = page),
              itemCount: _slides.length,
              itemBuilder: (context, index) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(_slides[index]['image']!, fit: BoxFit.cover, errorBuilder: (c, e, s) => Container(color: ink)),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter, end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black.withValues(alpha: 0.1), Colors.black.withValues(alpha: 0.8), Colors.black.withValues(alpha: 0.95)],
                          stops: const [0.4, 0.6, 0.85, 1.0],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(30, 0, 30, 120),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_slides[index]['title']!, style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.white, height: 1.2)),
                          const SizedBox(height: 15),
                          Text(_slides[index]['desc']!, style: const TextStyle(fontSize: 16, color: Colors.white70, height: 1.5)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 40),
                child: Column(
                  children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(_slides.length, (index) => buildDot(index))),
                    const SizedBox(height: 30),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: primary),
                        onPressed: () {
                          _timer?.cancel();
                          Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginSelectionScreen()));
                        },
                        child: const Text('Get Started'),
                      ),
                    ),
                    if (!DemoMode.active) ...[
                      const SizedBox(height: 6),
                      TextButton(
                        onPressed: () => startDemoFlow(context),
                        style: TextButton.styleFrom(foregroundColor: Colors.white70),
                        child: const Text('Training demo (works offline)'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildDot(int index) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 5),
      height: 8, width: _currentPage == index ? 24 : 8,
      decoration: BoxDecoration(color: _currentPage == index ? Colors.white : Colors.white30, borderRadius: BorderRadius.circular(4)),
    );
  }
}
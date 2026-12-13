import 'dart:async';

import 'package:flutter/material.dart';

import 'theme.dart';

/// One announcement to show: a title and its message.
class TickerItem {
  const TickerItem({required this.title, required this.body});
  final String title;
  final String body;
}

/// Announcements that move.
/// - The card slides in from the right when it first appears.
/// - Several announcements slide past one another every few seconds.
/// - A message too long for the card scrolls across it like a news ticker.
/// - The megaphone gently pulses.
/// Tapping the card opens the full message. If the phone has "reduce motion"
/// switched on, everything stays still.
class AnnouncementTicker extends StatefulWidget {
  const AnnouncementTicker({
    super.key,
    required this.items,
    this.interval = const Duration(seconds: 7),
  });

  final List<TickerItem> items;
  final Duration interval;

  @override
  State<AnnouncementTicker> createState() => _AnnouncementTickerState();
}

class _AnnouncementTickerState extends State<AnnouncementTicker>
    with SingleTickerProviderStateMixin {
  static const int _maxItems = 6;
  static const Color _amber = Color(0xFFFFF8E1);

  late PageController _pages;
  late final AnimationController _pulse;
  Timer? _timer;
  int _current = 0;

  int get _count => widget.items.length.clamp(0, _maxItems);

  PageController _newController() =>
      // With several items the pages repeat for ever, so the slide always moves forward.
      PageController(initialPage: _count > 1 ? 10000 : 0);

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _pages = _newController();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant AnnouncementTicker old) {
    super.didUpdateWidget(old);
    if (old.items.length.clamp(0, _maxItems) != _count) {
      _pages.dispose();
      _pages = _newController();
      _current = 0;
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    _pulse.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_count < 2) return;
    _timer = Timer.periodic(widget.interval, (_) {
      if (!mounted || !_pages.hasClients) return;
      if (MediaQuery.disableAnimationsOf(context)) return;
      _pages.nextPage(
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  void _open(TickerItem item) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item.title),
        content: SingleChildScrollView(child: Text(item.body)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items.take(_maxItems).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    final animate = !MediaQuery.disableAnimationsOf(context);
    final current = items[_current % items.length];

    final card = Material(
      color: _amber,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFFFE2A8)),
      ),
      child: InkWell(
        onTap: () => _open(current),
        child: SizedBox(
          height: 98,
          child: Stack(
            children: [
              PageView.builder(
                controller: _pages,
                itemCount: items.length > 1 ? null : 1,
                onPageChanged: (i) => setState(() => _current = i % items.length),
                itemBuilder: (context, i) => _TickerPage(
                  item: items[i % items.length],
                  pulse: _pulse,
                  animate: animate,
                ),
              ),
              if (items.length > 1)
                Positioned(
                  right: 14,
                  bottom: 9,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < items.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 300),
                          width: i == _current % items.length ? 16 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: i == _current % items.length
                                ? Colors.orange
                                : Colors.orange.withAlpha(80),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!animate) return card;
    // Slide in from the right and fade in, once, when the card first appears.
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset((1 - v) * 44, 0), child: child),
      ),
      child: card,
    );
  }
}

class _TickerPage extends StatelessWidget {
  const _TickerPage({required this.item, required this.pulse, required this.animate});
  final TickerItem item;
  final Animation<double> pulse;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final body = item.body.replaceAll(RegExp(r'\s+'), ' ').trim();
    const bodyStyle = TextStyle(fontSize: 13, color: muted);

    final icon = Container(
      width: 46,
      height: 46,
      decoration: const BoxDecoration(color: Color(0xFFFFE9B0), shape: BoxShape.circle),
      child: const Icon(Icons.campaign_rounded, color: Colors.orange, size: 26),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          animate
              ? ScaleTransition(
                  scale: Tween<double>(begin: .92, end: 1.08)
                      .animate(CurvedAnimation(parent: pulse, curve: Curves.easeInOut)),
                  child: icon,
                )
              : icon,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: ink),
                ),
                const SizedBox(height: 4),
                if (body.isNotEmpty)
                  animate
                      ? _Marquee(text: body, style: bodyStyle)
                      : Text(body, maxLines: 2, overflow: TextOverflow.ellipsis, style: bodyStyle),
                const SizedBox(height: 12), // room for the dots
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A single line of text that scrolls from right to left when it is too long for
/// the space, and simply stays put when it fits.
class _Marquee extends StatefulWidget {
  const _Marquee({required this.text, required this.style});
  final String text;
  final TextStyle style;

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> with SingleTickerProviderStateMixin {
  static const double _gap = 48; // empty space before the text comes round again
  static const double _speed = 38; // pixels per second

  late final AnimationController _c = AnimationController(vsync: this);
  bool _scrolling = false;
  double _cycle = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _sync(bool scrolling, double cycle) {
    if (scrolling == _scrolling && (cycle - _cycle).abs() < 0.5) return;
    _scrolling = scrolling;
    _cycle = cycle;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _c.stop();
      _c.value = 0;
      if (!scrolling) return;
      _c.duration = Duration(milliseconds: (cycle / _speed * 1000).round());
      // Let the reader see the start of the message before it begins to move.
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        if (mounted && _scrolling) _c.repeat();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final width = painter.width;
        painter.dispose();
        final needsScroll = width > box.maxWidth;
        _sync(needsScroll, width + _gap);

        Widget line() => Text(widget.text, maxLines: 1, softWrap: false, style: widget.style);
        return SizedBox(
          height: 20,
          width: double.infinity,
          child: needsScroll
              ? ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.centerLeft,
                    minWidth: 0,
                    maxWidth: double.infinity,
                    child: AnimatedBuilder(
                      animation: _c,
                      builder: (context, _) => Transform.translate(
                        offset: Offset(-_c.value * _cycle, 0),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [line(), const SizedBox(width: _gap), line()],
                        ),
                      ),
                    ),
                  ),
                )
              : Align(alignment: Alignment.centerLeft, child: line()),
        );
      },
    );
  }
}

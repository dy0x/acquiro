import 'package:flutter/material.dart';

class VerseScrollView extends StatefulWidget {
  final int itemCount;
  final int initialIndex;
  final IndexedWidgetBuilder itemBuilder;

  const VerseScrollView({
    super.key,
    required this.itemCount,
    required this.initialIndex,
    required this.itemBuilder,
  });

  @override
  State<VerseScrollView> createState() => _VerseScrollViewState();
}

class _VerseScrollViewState extends State<VerseScrollView> {
  final _controller = ScrollController();
  final _centerKey = UniqueKey();

  @override
  void didUpdateWidget(VerseScrollView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialIndex != widget.initialIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) _controller.jumpTo(0);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount == 0) return const SizedBox.shrink();
    final index = widget.initialIndex.clamp(0, widget.itemCount - 1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: CustomScrollView(
        controller: _controller,
        center: _centerKey,
        slivers: [
          SliverList.builder(
            itemCount: index,
            itemBuilder: (context, i) =>
                widget.itemBuilder(context, index - i - 1),
          ),
          SliverList.builder(
            key: _centerKey,
            itemCount: widget.itemCount - index,
            itemBuilder: (context, i) => widget.itemBuilder(context, index + i),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: MediaQuery.paddingOf(context).bottom + 76),
          ),
        ],
      ),
    );
  }
}

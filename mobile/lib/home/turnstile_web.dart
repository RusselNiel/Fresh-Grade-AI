import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget buildTurnstileFrame({
  required String pageUrl,
  required ValueChanged<String> onMessage,
}) => _TurnstileFrame(
  key: ValueKey(pageUrl),
  pageUrl: pageUrl,
  onMessage: onMessage,
);

class _TurnstileFrame extends StatefulWidget {
  const _TurnstileFrame({
    super.key,
    required this.pageUrl,
    required this.onMessage,
  });

  final String pageUrl;
  final ValueChanged<String> onMessage;

  @override
  State<_TurnstileFrame> createState() => _TurnstileFrameState();
}

class _TurnstileFrameState extends State<_TurnstileFrame> {
  web.HTMLIFrameElement? _iframe;
  late final JSFunction _listener;

  @override
  void initState() {
    super.initState();
    final origin = Uri.parse(widget.pageUrl).origin;

    _listener = ((web.Event event) {
      final message = event as web.MessageEvent;
      if (!mounted || _iframe == null || message.origin != origin) return;

      final data = message.data;
      if (data == null || !data.isA<JSString>()) return;
      widget.onMessage((data as JSString).toDart);
    }).toJS;

    web.window.addEventListener('message', _listener);
  }

  @override
  void dispose() {
    web.window.removeEventListener('message', _listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (Object element) {
        final iframe = element as web.HTMLIFrameElement;
        _iframe = iframe;
        iframe.style
          ..border = '0'
          ..width = '100%'
          ..height = '100%';
        iframe.src = widget.pageUrl;
      },
    );
  }
}

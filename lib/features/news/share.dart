import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';

/// Opens the phone's own share sheet. iPads need to know where it comes from.
Future<void> shareText(BuildContext context, String text) {
  final box = context.findRenderObject() as RenderBox?;
  return Share.share(text, sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size);
}

class ShareButton extends StatelessWidget {
  const ShareButton(this.content, {super.key});
  final Content content;
  @override
  Widget build(BuildContext context) {
    final web = context.read<ConfigCubit>().state.webUrl;
    return IconButton(tooltip: 'Partager', icon: Icon(Icons.adaptive.share_rounded), onPressed: () => shareText(context, [content.title, if (web != null) '$web/${content.type}/${content.id}'].join('\n')));
  }
}

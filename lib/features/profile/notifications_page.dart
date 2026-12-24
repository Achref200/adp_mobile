import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});
  static const _tabs = ['/home', '/projects', '/news', '/pass', '/profile'];
  @override
  Widget build(BuildContext context) {
    final inbox = context.read<InboxCubit>();
    return BlocBuilder<InboxCubit, Loaded<List<Notice>>>(
      builder: (context, state) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), title: const Text('Notifications'), actions: [if (inbox.unread > 0) TextButton(onPressed: inbox.markRead, child: const Text('Tout marquer lu')), const SizedBox(width: Gap.s)]),
        body: PageList(onRefresh: inbox.load, children: [
          LoadView(state, retry: inbox.load, empty: const Blank(title: 'Tout est calme', text: 'Votre adhésion, vos dons et les nouvelles des projets s’annonceront ici.'), builder: (notices) => Group(children: [
                for (final notice in notices)
                  ListTile(
                    tileColor: notice.read ? null : context.c.tint, title: Text(notice.title, style: notice.read ? null : context.t.titleMedium), subtitle: Text([if (notice.body.isNotEmpty) notice.body, recently(notice.createdAt)].join('\n')),
                    trailing: notice.read ? null : Semantics(label: 'Non lue', child: Container(width: 9, height: 9, decoration: BoxDecoration(color: context.c.action, shape: BoxShape.circle))),
                    onTap: () {
                      if (!notice.read) inbox.markRead(notice.id);
                      final link = notice.link;
                      if (link != null && link.startsWith('/')) _tabs.contains(link) ? context.go(link) : context.push(link);
                    },
                  ),
              ])),
        ]),
      ),
    );
  }
}

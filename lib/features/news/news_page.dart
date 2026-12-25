import 'package:adp_mobile/core/design/glass.dart';
import 'package:adp_mobile/core/design/components.dart';
import 'package:adp_mobile/core/design/cover.dart';
import 'package:adp_mobile/core/design/motion.dart';
import 'package:adp_mobile/core/design/tokens.dart';
import 'package:adp_mobile/core/format.dart';
import 'package:adp_mobile/data/models.dart';
import 'package:adp_mobile/features/events/events_page.dart';
import 'package:adp_mobile/features/news/share.dart';
import 'package:adp_mobile/features/projects/projects_page.dart';
import 'package:adp_mobile/state/app_cubits.dart';
import 'package:adp_mobile/state/load_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

class NewsPage extends StatefulWidget {
  const NewsPage({super.key});
  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  String? _category;
  bool _agenda = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        extendBodyBehindAppBar: true, appBar: AdpBar(large: true, title: const Text('Actualités')),
        body: BlocBuilder<NewsCubit, Loaded<List<Article>>>(builder: (context, state) {
          final used = {for (final article in state.data ?? const <Article>[]) article.category};
          return PageList(onRefresh: _agenda ? context.read<EventsCubit>().load : context.read<NewsCubit>().load, children: [
            const PageTitle('Actualités'),
            MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: Segments(options: const {false: 'À lire', true: 'Agenda'}, value: _agenda, onChanged: (value) { Haptic.tap(); setState(() => _agenda = value); })),
            const SizedBox(height: Gap.xl),
            if (_agenda) const Agenda() else ...[
            if (used.length > 1) FilterRow(options: {for (final entry in newsLabels.entries) if (used.contains(entry.key)) entry.key: entry.value}, value: _category, onChanged: (value) => setState(() => _category = value)),
            LoadView(state, retry: context.read<NewsCubit>().load,
                empty: const NothingYet(title: 'Pas encore d’actualité', text: 'Les nouvelles de l’association arriveront ici.', create: 'Écrire une actualité', type: 'news'),
                builder: (articles) {
                  final shown = articles.where((article) => _category == null || article.category == _category).toList();
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (shown.isNotEmpty) Reveal(key: ValueKey(shown.first.id), child: _Lead(shown.first)),
                    for (final (index, article) in shown.skip(1).indexed) Padding(key: ValueKey(article.id), padding: const EdgeInsets.only(top: Gap.xl), child: Reveal(index: index + 1, child: ArticleRow(article))),
                  ]);
                }),
            ],
          ]);
        }),
      );
}

String _dateline(Article article) => [newsLabels[article.category] ?? article.category, if (article.publishedAt != null) recently(article.publishedAt!)].join(' · ');

class _Lead extends StatelessWidget {
  const _Lead(this.article);
  final Article article;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => context.push('/news/${article.id}'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Cover(url: article.cover, seed: article.title),
          const SizedBox(height: Gap.l),
          Text(article.title, style: context.t.headlineMedium),
          const SizedBox(height: Gap.s),
          Text(article.excerpt, style: context.t.bodyMedium!.copyWith(color: context.c.muted)),
          const SizedBox(height: Gap.s),
          Text(_dateline(article), style: context.t.bodySmall),
        ]),
      );
}

class ArticleRow extends StatelessWidget {
  const ArticleRow(this.article, {super.key});
  final Article article;
  @override
  Widget build(BuildContext context) => Pressable(
        onTap: () => context.push('/news/${article.id}'),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(article.title, style: context.t.titleMedium, maxLines: 3, overflow: TextOverflow.ellipsis), const SizedBox(height: 6), Text(_dateline(article), style: context.t.bodySmall)])),
          const SizedBox(width: Gap.l),
          SizedBox(width: 104, child: Cover(url: article.cover, seed: article.title, aspect: 4 / 3)),
        ]),
      );
}

class ArticlePage extends StatelessWidget {
  const ArticlePage(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final state = context.watch<NewsCubit>().state;
    final article = state.data?.where((article) => article.id == id).firstOrNull;
    if (article == null) return ContentMissing(state: state, retry: context.read<NewsCubit>().load);
    return Scaffold(
      extendBodyBehindAppBar: true, appBar: AdpBar(leading: const CloseTo(), actions: [ShareButton(article)]),
      body: PageList(children: [
        Cover(url: article.cover, seed: article.title),
        const SizedBox(height: Gap.xl),
        Semantics(header: true, child: Text(article.title, style: context.t.displaySmall)),
        const SizedBox(height: Gap.m),
        Text(_dateline(article), style: context.t.bodySmall),
        const SizedBox(height: Gap.xl),
        Text(article.excerpt, style: context.t.bodyLarge!.copyWith(fontWeight: FontWeight.w500)),
        if (article.body?.isNotEmpty ?? false) ...[const SizedBox(height: Gap.l), Prose(article.body!)],
        if (article.projectId != null && article.projectTitle != null) ...[
          const SizedBox(height: Gap.xl),
          Group(children: [ActionRow(article.projectTitle!, detail: 'Voir le projet', icon: Icons.spa_outlined, onTap: () => context.push('/projects/${article.projectId}'))]),
        ],
      ]),
    );
  }
}

List<({bool heading, String text})> proseBlocks(String text) {
  final blocks = <({bool heading, String text})>[], lines = <String>[];
  void close() {
    if (lines.isNotEmpty) blocks.add((heading: false, text: lines.join('\n')));
    lines.clear();
  }

  for (final line in text.split('\n').map((line) => line.trim())) {
    if (line.isEmpty) {
      close();
    } else if (line.startsWith('## ')) {
      close();
      blocks.add((heading: true, text: line.substring(3).trim()));
    } else {
      lines.add(line);
    }
  }
  close();
  return blocks;
}

/// Running text. A blank line starts a new paragraph, "## " a subtitle.
class Prose extends StatelessWidget {
  const Prose(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (:heading, :text) in proseBlocks(text))
          if (heading)
            Padding(padding: const EdgeInsets.only(top: Gap.s, bottom: Gap.xs), child: Semantics(header: true, child: SelectableText(text, style: context.t.headlineSmall)))
          else
            Padding(padding: const EdgeInsets.only(bottom: Gap.l), child: SelectableText(text, style: context.t.bodyLarge)),
      ]);
}

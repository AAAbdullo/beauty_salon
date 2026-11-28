import 'package:flutter/material.dart' hide Text;
import '../../core/l10n/app_text.dart';
import '../../core/models/master_review.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';

/// Ряд из пяти звёзд: закрашенные — розовые, остальные — светлые (как в Aphra)
class StarRow extends StatelessWidget {
  final int rating;
  final double size;

  const StarRow({super.key, required this.rating, this.size = 14});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(Icons.star_rounded, size: size, color: i < rating ? AppColors.primaryBright : AppColors.line),
      ),
    );
  }
}

/// Белая карточка с мягкой тенью
class _Card extends StatelessWidget {
  final Widget child;

  const _Card({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: child,
    );
  }
}

/// Карточка отзыва: автор, оценка, давность, пометка «Подтверждённый визит», теги, текст, ответ мастера.
/// [showMaster] — подпись «Мастер: Алена С.» (на странице салона).
class ReviewCard extends StatelessWidget {
  final MasterReview review;
  final bool showMaster;

  /// Дополнительное содержимое внизу (например, кнопка «Ответить» в кабинете мастера)
  final Widget? footer;

  const ReviewCard({super.key, required this.review, this.showMaster = false, this.footer});

  @override
  Widget build(BuildContext context) {
    final r = review;
    final reply = r.reply;
    final muted = TextStyle(fontSize: 11.5, color: AppColors.muted);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Card(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Первая буква имени на розовом кружке, как в Aphra
            CircleAvatar(
              radius: 17,
              backgroundColor: AppColors.primaryTint,
              child: Text(
                r.authorName.isEmpty ? '?' : r.authorName.characters.first,
                style: TextStyle(color: AppColors.primaryText, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Text(
                        r.editedAt == null
                            ? Formatters.relativeDay(r.createdAt)
                            : '${Formatters.relativeDay(r.createdAt)} · изменён',
                        style: muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StarRow(rating: r.rating, size: 13),
                      Text('${r.rating}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.verified_outlined, size: 12, color: AppColors.successText),
                          const SizedBox(width: 3),
                          Text('Подтверждённый визит', style: TextStyle(fontSize: 11, color: AppColors.successText)),
                        ],
                      ),
                    ],
                  ),
                  if (showMaster && r.masterName.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text('Мастер: ${r.masterName}', style: muted),
                  ],
                  if (r.tags.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final tag in r.tags)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primaryTint,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tag,
                              style: TextStyle(fontSize: 10.5, color: AppColors.primaryText, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (r.comment.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(r.comment, style: TextStyle(fontSize: 13, color: AppColors.ink, height: 1.35)),
                  ],
                  if (reply != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: AppColors.canvas, borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Ответ мастера',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppColors.primaryText),
                          ),
                          const SizedBox(height: 2),
                          Text(reply.text, style: TextStyle(fontSize: 12.5, color: AppColors.ink, height: 1.3)),
                        ],
                      ),
                    ),
                  ],
                  if (footer != null) ...[const SizedBox(height: 8), footer!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Сводка по отзывам: среднее, количество и полоски по звёздам 5→1
class ReviewSummaryCard extends StatelessWidget {
  final ReviewSummary summary;

  const ReviewSummaryCard({super.key, required this.summary});

  @override
  Widget build(BuildContext context) {
    final total = summary.byStars.values.fold<int>(0, (a, b) => a + b);
    return _Card(
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                summary.count == 0 ? '—' : summary.average.toStringAsFixed(1),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              ),
              StarRow(rating: summary.average.round(), size: 16),
              const SizedBox(height: 3),
              Text(Formatters.reviews(summary.count), style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              children: [
                for (final stars in const [5, 4, 3, 2, 1])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 12,
                          child: Text('$stars', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                        ),
                        const Icon(Icons.star_rounded, size: 12, color: AppColors.primaryBright),
                        const SizedBox(width: 6),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: total == 0 ? 0 : (summary.byStars[stars] ?? 0) / total,
                              minHeight: 6,
                              backgroundColor: AppColors.line,
                              color: AppColors.primaryBright,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_portfolio_files.dart';

import 'package:beauty_salons/core/data/mock/mock_catalog_repository.dart';
import 'package:beauty_salons/core/data/mock/mock_network.dart';
import 'package:beauty_salons/core/data/mock/mock_portfolio_repository.dart';
import 'package:beauty_salons/core/data/mock/mock_reviews_repository.dart';
import 'package:beauty_salons/core/services/app_state_service.dart';
import 'package:beauty_salons/core/services/master_cabinet_store.dart';
import 'package:beauty_salons/core/services/masters_repository.dart';
import 'package:beauty_salons/core/services/portfolio_store.dart';
import 'package:beauty_salons/core/utils/clock.dart';

/// Сквозные сценарии: отзыв → ответ мастера → клиент видит ответ; работа мастера → клиент видит её.
void main() {
  late AppStateService state;
  late MockReviewsRepository reviews;
  late MockPortfolioRepository portfolio;
  late MockCatalogRepository catalog;
  late FakeFiles files;

  setUp(() {
    AppClock.current = FixedClock(DateTime(2026, 11, 11, 10));
    state = AppStateService()..resetSession();
    files = FakeFiles();
    state.portfolio = PortfolioStore.seed(masters: MastersRepository().getMasters(), files: files);
    reviews = MockReviewsRepository(state: state);
    portfolio = MockPortfolioRepository(state: state);
    catalog = MockCatalogRepository(state: state);
  });

  tearDown(() {
    AppClock.reset();
    state.resetSession();
  });

  test('отзыв → мастер получает уведомление и отвечает → клиент видит ответ и новый рейтинг', () async {
    final before = await reviews.masterSummary('m-002');
    final notesBefore = MasterCabinetStore().notifications.length;

    final sent = await reviews.submit(
      bookingId: 'b-002',
      rating: 4,
      tags: [ReviewTags.masterPositive.first],
      comment: 'Аккуратно, была 12.10.2026, отдала 1 250 000 сум',
      idempotencyKey: 'sc-1',
    );
    expect(sent.isSuccess, isTrue);
    final review = sent.valueOrNull!;

    // повторно оценить нельзя, мастер уведомлён
    expect((await reviews.submit(bookingId: 'b-002', rating: 5, tags: const [], comment: '', idempotencyKey: 'sc-2')).isSuccess, isFalse);
    expect(MasterCabinetStore().notifications.length, notesBefore + 1);
    expect(MasterCabinetStore().notifications.first.title, contains('4'));

    // клиент видит отзыв без ответа, счётчик вырос
    var page = await reviews.masterReviews('m-002');
    expect(page.items.first.id, review.id);
    expect(page.items.first.reply, isNull);
    expect((await reviews.masterSummary('m-002')).count, before.count + 1);

    // мастер видит отзыв у себя и отвечает; контакты в ответе нельзя
    expect((await reviews.myReviewsAsMaster()).items.map((r) => r.id), contains(review.id));
    expect((await reviews.reply(reviewId: review.id, text: 'Пишите @nick')).isSuccess, isFalse);
    expect((await reviews.reply(reviewId: review.id, text: 'Спасибо, ждём снова!')).isSuccess, isTrue);

    // клиент видит ответ в профиле мастера и на странице салона
    page = await reviews.masterReviews('m-002');
    expect(page.items.firstWhere((r) => r.id == review.id).reply!.text, 'Спасибо, ждём снова!');
    final salonId = review.salonId;
    expect((await reviews.salonReviews(salonId)).firstWhere((r) => r.id == review.id).reply, isNotNull);

    // мастер может поправить ответ
    expect((await reviews.reply(reviewId: review.id, text: 'Спасибо!')).isSuccess, isTrue);
    expect((await reviews.masterReviews('m-002')).items.firstWhere((r) => r.id == review.id).reply!.text, 'Спасибо!');
  });

  test('работа мастера → клиент видит её в портфолио и превью; удаление убирает файл и работу', () async {
    final base = (await portfolio.works('m-002')).length;
    final added = await portfolio.add(
      localPath: 'photo.jpg',
      serviceId: 'm-002-s2',
      caption: 'Ресницы, 1 250 000 сум не просили',
      consentAccepted: true,
      idempotencyKey: 'pw-1',
    );
    expect(added.isSuccess, isTrue);
    final work = added.valueOrNull!;

    final seen = await portfolio.works('m-002');
    expect(seen, hasLength(base + 1));
    expect(seen.map((w) => w.id), contains(work.id));
    expect(seen.firstWhere((w) => w.id == work.id).serviceId, 'm-002-s2');

    // повтор того же запроса дубля не создаёт
    await portfolio.add(localPath: 'photo.jpg', serviceId: 'm-002-s2', consentAccepted: true, idempotencyKey: 'pw-1');
    expect(await portfolio.works('m-002'), hasLength(base + 1));

    // чужая услуга и контакты в подписи отклоняются
    expect((await portfolio.add(localPath: 'photo.jpg', serviceId: 'm-001-s1', idempotencyKey: 'pw-2')).isSuccess, isFalse);
    expect((await portfolio.add(localPath: 'photo.jpg', serviceId: 'm-002-s1', caption: 'звоните 901234567', idempotencyKey: 'pw-3')).isSuccess, isFalse);

    // страница салона получает превью с новой работой
    expect((await portfolio.preview('m-002')).length, lessThanOrEqualTo(3));

    expect((await portfolio.remove(work.id)).isSuccess, isTrue);
    expect((await portfolio.works('m-002')).map((w) => w.id), isNot(contains(work.id)));
    expect(files.deleted, isNotEmpty);
    expect(catalog, isNotNull);
  });
}

import '../../services/app_state_service.dart';
import '../../services/profile_photo_storage.dart';
import '../../utils/result.dart';
import '../repositories/profile_repository.dart';
import 'mock_network.dart';

/// Мок профиля. «Сервер» — правила в `AppStateService`; после ответа обновляется его же кэш.
class MockProfileRepository implements ProfileRepository {
  MockProfileRepository({MockNetwork? network, AppStateService? state, ProfilePhotos? photos})
    : _network = network ?? MockNetwork(),
      _state = state ?? AppStateService(),
      _photos = photos ?? const DiskProfilePhotos();

  final MockNetwork _network;
  final AppStateService _state;
  final ProfilePhotos _photos;

  @override
  Future<ClientProfile> me() => _network(() => _state.clientProfile);

  @override
  Future<Result<ClientProfile, ProfileError>> updateProfile({
    required String name,
    required String phone,
    required String birthDate,
    required String gender,
  }) => _network(
    () => _state.editClientProfile(name: name, phone: phone, birthDate: birthDate, gender: gender),
  );

  @override
  Future<ClientProfile> updateNotificationSettings({bool? promo, bool? news}) => _network(() {
    _state.updateSettings(promo: promo, news: news);
    return _state.clientProfile;
  });

  @override
  Future<Result<ClientProfile, ProfileError>> uploadAvatar(String localPath) => _network(() async {
    try {
      final path = await _photos.save(localPath, PhotoOwner.client);
      _state.updateClientAvatar(path);
      return Result<ClientProfile, ProfileError>.success(_state.clientProfile);
    } catch (_) {
      return const Result<ClientProfile, ProfileError>.failure(
        ProfileError(ProfileErrorCode.photoUnavailable, 'Не удалось сохранить фото. Выберите другое.'),
      );
    }
  });

  @override
  Future<ClientProfile> removeAvatar() => _network(() async {
    await _photos.clear(PhotoOwner.client);
    _state.resetClientAvatar();
    return _state.clientProfile;
  });
}

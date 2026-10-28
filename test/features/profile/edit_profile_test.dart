import 'dart:io';

import 'package:chumme/core/api/api_exception.dart';
import 'package:chumme/core/api/avatar_url.dart';
import 'package:chumme/core/api/json.dart';
import 'package:chumme/core/auth/app_user.dart';
import 'package:chumme/core/auth/auth_api.dart';
import 'package:chumme/core/auth/auth_session.dart';
import 'package:chumme/core/files/device_files.dart';
import 'package:chumme/core/files/file_upload_repository.dart';
import 'package:chumme/core/files/image_cropper.dart';
import 'package:chumme/core/storage/token_storage.dart';
import 'package:chumme/ds/chumme_theme.dart';
import 'package:chumme/ds/widgets/widgets.dart';
import 'package:chumme/features/collab/providers/liked_songs.dart';
import 'package:chumme/features/moderation/data/moderation_repository.dart';
import 'package:chumme/features/profile/data/device_cover.dart';
import 'package:chumme/features/profile/screens/profile_screen.dart';
import 'package:chumme/features/profile/widgets/profile_cover.dart';
import 'package:chumme/features/profile/widgets/profile_header.dart';
import 'package:chumme/features/settings/data/account_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../collab/fakes.dart' show InMemoryLikedSongsStore;
import '../community/fake_voice_recorder.dart';
import '../moderation/fakes.dart';

const mina = AppUser(
  id: 'me',
  email: 'mina@x.y',
  username: 'mina',
  name: 'Mina Park',
  raw: {'id': 'me', 'email': 'mina@x.y', 'username': 'mina', 'name': 'Mina Park'},
);

/// Signed in as [mina]; profile changes land on [changes] and the state.
class _FakeAuthSession extends AuthSession {
  final changes = <Json>[];

  @override
  AuthState build() => const Authenticated(mina);

  @override
  Future<void> applyProfileChanges(Json changes) async {
    this.changes.add(changes);
    final current = state as Authenticated;
    state = Authenticated(AppUser.fromJson({...current.user.toJson(), ...changes}));
  }
}

class _FakeAccountRepository extends AccountRepository {
  _FakeAccountRepository() : super(Dio(), TokenStorage());

  final calls = <String>[];
  ApiException? failWith;

  @override
  Future<void> updateProfile({String? name, String? username, String? avatarFileId}) async {
    calls.add('profile name=$name username=$username avatar=$avatarFileId');
    if (failWith != null) throw failWith!;
  }

  ApiException? coverFailWith;

  @override
  Future<void> updateCoverPhoto(String fileId) async {
    calls.add('cover $fileId');
    if (coverFailWith != null) throw coverFailWith!;
  }
}

class _FakeImagePicker extends ImagePickerDevice {
  _FakeImagePicker(this.onPick);

  final Future<PickedImage?> Function() onPick;

  @override
  Future<PickedImage?> pick() => onPick();
}

/// Images don't decode in widget tests, so the framing screen is skipped:
/// it hands back a PNG named after the picked file.
class _FakeImageCropper extends ImageCropper {
  _FakeImageCropper({this.backOut = false});

  final bool backOut;
  final framed = <({String path, double aspectRatio, bool round})>[];

  @override
  Future<PickedImage?> crop(
    BuildContext context,
    PickedImage image, {
    double aspectRatio = 1,
    bool round = false,
  }) async {
    framed.add((path: image.file.path, aspectRatio: aspectRatio, round: round));
    if (backOut) return null;
    return PickedImage(file: File('framed_${image.file.path}.png'), contentType: 'image/png');
  }
}

/// [DeviceCovers] without the disk: a save "keeps" the file under `kept/`.
class _MemoryCovers extends DeviceCovers {
  _MemoryCovers() : super(() async => Directory.systemTemp);

  final saved = <(String userId, String path, String extension)>[];
  final _current = <String, File>{};

  @override
  Future<File?> current(String userId) async => _current[userId];

  @override
  Future<File> save(String userId, File picked, {required String extension}) async {
    saved.add((userId, picked.path, extension));
    return _current[userId] = File('kept/${picked.path}');
  }
}

class _FakeAuthApi extends AuthApi {
  _FakeAuthApi() : super(Dio());

  Future<AppUser> Function() answer = () async => mina;

  @override
  Future<AppUser> me() => answer();
}

class _MemoryTokenStorage extends TokenStorage {
  Map<String, dynamic>? user = mina.toJson();

  @override
  Future<String?> readAccessToken() async => 'at';

  @override
  Future<Map<String, dynamic>?> readUser() async => user;

  @override
  Future<void> writeUser(Map<String, dynamic> user) async => this.user = user;
}

void main() {
  group('the sheet', () {
    late _FakeAuthSession session;
    late _FakeAccountRepository account;
    late FakeFileUploadRepository uploads;
    late _MemoryCovers covers;

    late _FakeImageCropper cropper;

    Future<void> pump(
      WidgetTester tester, {
      ImagePickerDevice? picker,
      bool backOutOfFraming = false,
    }) async {
      cropper = _FakeImageCropper(backOut: backOutOfFraming);
      session = _FakeAuthSession();
      account = _FakeAccountRepository();
      covers = _MemoryCovers();
      uploads = FakeFileUploadRepository()
        ..answer = () async =>
            const UploadedFile(id: 'img-1', fileUrl: 'https://cdn.test/images/me.jpg');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authSessionProvider.overrideWith(() => session),
            likedSongsStoreProvider.overrideWithValue(InMemoryLikedSongsStore()),
            accountRepositoryProvider.overrideWithValue(account),
            fileUploadRepositoryProvider.overrideWithValue(uploads),
            moderationRepositoryProvider.overrideWithValue(FakeModerationRepository()),
            deviceCoversProvider.overrideWithValue(covers),
            if (picker != null) imagePickerDeviceProvider.overrideWithValue(picker),
            imageCropperProvider.overrideWithValue(cropper),
          ],
          child: MaterialApp(
            theme: buildChummeTheme(),
            // The ambient background drifts forever otherwise.
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!,
            ),
            home: const ProfileScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Through the menu on the cover.
    Future<void> open(WidgetTester tester) async {
      await tester.tap(
        find.byWidgetPredicate((w) => w is ChummeIconButton && w.semanticLabel == 'Profile menu'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit profile'));
      await tester.pumpAndSettle();
    }

    Finder field(String label) => find.widgetWithText(TextField, label);

    Future<void> save(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('name and username save, and the tab shows them', (tester) async {
      await pump(tester);
      await open(tester);
      expect(tester.widget<TextField>(field('Name')).controller!.text, 'Mina Park');

      await tester.enterText(field('Name'), '  Mina Kim ');
      await tester.enterText(field('Username'), 'minak');
      await save(tester);

      expect(account.calls, ['profile name=Mina Kim username=minak avatar=null']);
      expect(session.changes, [
        {'name': 'Mina Kim', 'username': 'minak'},
      ]);
      expect(uploads.uploads, isEmpty);
      expect(find.text('Profile updated'), findsOneWidget);
      expect(find.text('Mina Kim'), findsOneWidget);
      expect(find.text('@minak'), findsOneWidget);
    });

    testWidgets('tapping the photo opens it too', (tester) async {
      await pump(tester);
      await tester.tap(find.byType(ChummeAvatar));
      await tester.pumpAndSettle();
      expect(find.text('Change photo'), findsOneWidget);
    });

    testWidgets('a new photo is framed in a circle, and the framed square goes up first', (
      tester,
    ) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('me.jpg'), contentType: 'image/jpeg'),
        ),
      );
      await open(tester);

      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();
      expect(cropper.framed, [(path: 'me.jpg', aspectRatio: 1.0, round: true)]);
      await save(tester);

      final upload = uploads.uploads.single;
      expect(upload.path, 'framed_me.jpg.png');
      expect(upload.category, 'images');
      expect(upload.contentType, 'image/png');
      expect(upload.filename, 'avatar.png');
      // The file id, not its URL: the API takes `avatar` as a GUID.
      expect(account.calls, ['profile name=null username=null avatar=img-1']);
      expect(session.changes.single['avatar'], {
        'id': 'img-1',
        'fileUrl': 'https://cdn.test/images/me.jpg',
      });
    });

    testWidgets('backing out of framing keeps the photo as it was', (tester) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('me.jpg'), contentType: 'image/jpeg'),
        ),
        backOutOfFraming: true,
      );
      await open(tester);

      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(uploads.uploads, isEmpty);
      expect(account.calls, isEmpty);
    });

    testWidgets('a failed save keeps the sheet; trying again reuses the upload', (tester) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('me.png'), contentType: 'image/png'),
        ),
      );
      await open(tester);
      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();

      account.failWith = ApiException(message: 'Server is busy', kind: ApiErrorKind.server);
      await save(tester);
      expect(find.text('Server is busy'), findsOneWidget);
      expect(session.changes, isEmpty);

      account.failWith = null;
      await save(tester);
      expect(uploads.uploads, hasLength(1));
      expect(account.calls, hasLength(2));
      expect(session.changes, hasLength(1));
      expect(find.text('Profile updated'), findsOneWidget);
    });

    testWidgets('the camera on the cover opens the editor', (tester) async {
      await pump(tester);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is ChummeIconButton && w.semanticLabel == 'Change cover photo',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Change cover'), findsOneWidget);
    });

    testWidgets('a new cover is framed in the header shape, kept on this phone, and shown', (
      tester,
    ) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('beach.jpg'), contentType: 'image/jpeg'),
        ),
      );
      await open(tester);

      await tester.tap(find.text('Change cover'));
      await tester.pumpAndSettle();
      final framing = cropper.framed.single;
      expect(framing.path, 'beach.jpg');
      expect(framing.round, isFalse);
      expect(
        framing.aspectRatio,
        ProfileHeader.coverAspectRatio(tester.element(find.byType(ProfileCover).first)),
      );
      expect(framing.aspectRatio, greaterThan(1));

      await tester.enterText(field('Name'), 'Mina K');
      await save(tester);

      // The API has no cover field, so nothing goes up for it.
      expect(uploads.uploads, isEmpty);
      expect(account.calls, ['profile name=Mina K username=null avatar=null']);
      expect(covers.saved, [('me', 'framed_beach.jpg.png', 'png')]);
      expect(session.changes.single.containsKey(coverPhotoField), isFalse);
      expect(find.text('Profile updated'), findsOneWidget);
      expect(
        tester.widget<ProfileCover>(find.byType(ProfileCover)).file?.path,
        'kept/framed_beach.jpg.png',
      );
    });

    testWidgets('backing out of framing keeps the cover as it was', (tester) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('beach.jpg'), contentType: 'image/jpeg'),
        ),
        backOutOfFraming: true,
      );
      await open(tester);

      await tester.tap(find.text('Change cover'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(covers.saved, isEmpty);
    });

    testWidgets('a cover alone saves without touching the account', (tester) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => PickedImage(file: File('beach.png'), contentType: 'image/png'),
        ),
      );
      await open(tester);
      await tester.tap(find.text('Change cover'));
      await tester.pumpAndSettle();
      await save(tester);

      expect(account.calls, isEmpty);
      expect(session.changes, isEmpty);
      expect(covers.saved.single.$3, 'png');
      expect(find.text('Profile updated'), findsOneWidget);
    });

    testWidgets('a taken username shows on the field', (tester) async {
      await pump(tester);
      await open(tester);
      account.failWith = ApiException(
        message: 'Username already taken',
        kind: ApiErrorKind.server,
        statusCode: 409,
      );
      await tester.enterText(field('Username'), 'jiwoo');
      await save(tester);

      final decoration = tester.widget<TextField>(field('Username')).decoration!;
      expect(decoration.errorText, 'Username already taken');
    });

    testWidgets('short or cleared fields are refused before anything is sent', (tester) async {
      await pump(tester);
      await open(tester);
      await tester.enterText(field('Name'), '');
      await tester.enterText(field('Username'), 'ab');
      await save(tester);

      expect(find.text('Name must be 2-100 characters'), findsOneWidget);
      expect(find.text('Username must be 3-15 characters'), findsOneWidget);
      expect(account.calls, isEmpty);
    });

    testWidgets('saving with nothing changed just closes', (tester) async {
      await pump(tester);
      await open(tester);
      await save(tester);

      expect(account.calls, isEmpty);
      expect(find.text('Change photo'), findsNothing);
      expect(find.text('Profile updated'), findsNothing);
    });

    testWidgets("an image the upload won't take says so", (tester) async {
      await pump(
        tester,
        picker: _FakeImagePicker(
          () async => throw const FormatException('Choose a JPEG, PNG or WebP image.'),
        ),
      );
      await open(tester);
      await tester.tap(find.text('Change photo'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a JPEG, PNG or WebP image.'), findsOneWidget);
    });
  });

  group('AuthSession.applyProfileChanges', () {
    late _FakeAuthApi api;
    late _MemoryTokenStorage storage;
    late ProviderContainer container;

    setUp(() async {
      api = _FakeAuthApi();
      storage = _MemoryTokenStorage();
      container = ProviderContainer(
        overrides: [
          authApiProvider.overrideWithValue(api),
          tokenStorageProvider.overrideWithValue(storage),
        ],
      );
      addTearDown(container.dispose);
      container.read(authSessionProvider);
      await pumpEventQueue();
    });

    AppUser current() => container.read(currentUserProvider)!;

    const avatar = {'id': 'img-1', 'fileUrl': 'https://cdn.test/images/me.jpg'};

    test('a stale read cannot undo what was saved', () async {
      // The echo of the write: the old name, the avatar as a bare file id.
      api.answer = () async => AppUser.fromJson({
        ...mina.toJson(),
        'avatar': 'a3f1c2d4-0000-4000-8000-000000000001',
        'bio': 'from the server',
      });
      await container.read(authSessionProvider.notifier).applyProfileChanges({
        'name': 'Mina Kim',
        'avatar': avatar,
      });

      expect(current().name, 'Mina Kim');
      expect(current().avatarUrl, 'https://cdn.test/images/me.jpg');
      expect(current().raw['bio'], 'from the server');
      expect(storage.user?['name'], 'Mina Kim');
    });

    test('a failed read applies the changes to the cached user', () async {
      api.answer = () async => throw ApiException(message: 'offline', kind: ApiErrorKind.network);
      await container.read(authSessionProvider.notifier).applyProfileChanges({
        'username': 'minak',
        'avatar': avatar,
      });

      expect(current().username, 'minak');
      expect(current().email, 'mina@x.y');
      expect(current().avatarUrl, 'https://cdn.test/images/me.jpg');
      expect(storage.user?['username'], 'minak');
    });
  });
}

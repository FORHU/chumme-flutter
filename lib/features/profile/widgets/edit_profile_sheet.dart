import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/api/avatar_url.dart' show coverPhotoField, coverSavesToServer;
import '../../../core/api/error_message.dart';
import '../../../core/auth/app_user.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/device_files.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/files/image_cropper.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/sheets.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../auth/data/auth_validation.dart';
import '../../settings/data/account_repository.dart';
import '../data/device_cover.dart';
import 'profile_cover.dart';
import 'profile_header.dart';

/// Change your cover, photo, name and username. Returns true once saved. Port of RN
/// `modules/profile/components/EditProfileModal.tsx` with the save from
/// `app/(tabs)/profile.tsx`.
///
/// Changes from RN:
/// - Clearing your name is an error. RN dropped an empty name without a word
///   and closed as if it had saved.
/// - A username the server refuses shows on the Username field.
/// - Bio, Instagram and YouTube are left out. RN kept them in screen state
///   only and never drew a field for them.
/// - Saving again after a failure reuses the photos already uploaded.
/// - A cover photo, which RN doesn't have. The API can't store one yet, so
///   it's kept on this phone (see `coverSavesToServer`). Once it goes to the
///   server it saves before the rest, in its own request, so a refused cover
///   leaves your name and photo untouched.
Future<bool?> showEditProfileSheet(BuildContext context) =>
    showChummeSheet<bool>(context, builder: (_) => const _EditProfileForm());

class _EditProfileForm extends ConsumerStatefulWidget {
  const _EditProfileForm();

  @override
  ConsumerState<_EditProfileForm> createState() => _EditProfileFormState();
}

class _EditProfileFormState extends ConsumerState<_EditProfileForm> {
  /// The account as it was when the sheet opened; changes are measured
  /// against it.
  late final AppUser? _user = ref.read(currentUserProvider);
  late final _name = TextEditingController(text: _user?.name);
  late final _username = TextEditingController(text: _user?.username);
  String? _nameError;
  String? _usernameError;
  bool _saving = false;
  String? _failure;

  /// A new photo and cover, picked but not saved yet, and each once uploaded,
  /// so a retry after a failed save doesn't send it up again.
  PickedImage? _photo;
  UploadedFile? _uploaded;
  PickedImage? _cover;
  UploadedFile? _coverUploaded;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  bool get _nameChanged => _name.text.trim() != (_user?.name ?? '').trim();
  bool get _usernameChanged => _username.text.trim() != (_user?.username ?? '');

  /// Null when the user backs out or the pick fails (which says why).
  Future<PickedImage?> _pick() async {
    try {
      return await ref.read(imagePickerDeviceProvider).pick();
    } on FormatException catch (e) {
      if (mounted) setState(() => _failure = e.message);
    } on Object catch (e) {
      // Without this a denied photo-library permission looks like a dead button.
      Log.warn('[Profile] Photo pick failed: $e');
      if (mounted) setState(() => _failure = 'Could not open your photo library.');
    }
    return null;
  }

  /// The photo is framed in a circle before it's used, as it shows round.
  Future<void> _pickPhoto() async {
    final image = await _pick();
    if (image == null || !mounted) return;
    final framed = await ref.read(imageCropperProvider).crop(context, image, round: true);
    if (framed == null || !mounted) return;
    setState(() {
      _photo = framed;
      _uploaded = null;
      _failure = null;
    });
  }

  /// The cover is framed in the Profile tab header's shape on this phone.
  Future<void> _pickCover() async {
    final image = await _pick();
    if (image == null || !mounted) return;
    final framed = await ref
        .read(imageCropperProvider)
        .crop(context, image, aspectRatio: ProfileHeader.coverAspectRatio(context));
    if (framed == null || !mounted) return;
    setState(() {
      _cover = framed;
      _coverUploaded = null;
      _failure = null;
    });
  }

  Future<UploadedFile> _upload(PickedImage image, String name) => ref
      .read(fileUploadRepositoryProvider)
      .upload(
        image.file,
        category: 'images',
        contentType: image.contentType,
        filename: '$name.${image.extension}',
      );

  Future<UploadedFile> _uploadPhoto(PickedImage photo) async =>
      _uploaded ??= await _upload(photo, 'avatar');

  Future<UploadedFile> _uploadCover(PickedImage cover) async =>
      _coverUploaded ??= await _upload(cover, 'cover');

  Future<void> _submit() async {
    if (_saving) return;
    final nameError = _nameChanged ? validateName(_name.text) : '';
    final usernameError = _usernameChanged ? validateUsername(_username.text) : '';
    setState(() {
      _nameError = nameError.isEmpty ? null : nameError;
      _usernameError = usernameError.isEmpty ? null : usernameError;
      _failure = null;
    });
    if (nameError.isNotEmpty || usernameError.isNotEmpty) return;

    final navigator = Navigator.of(context);
    final name = _nameChanged ? _name.text.trim() : null;
    final username = _usernameChanged ? _username.text.trim() : null;
    final photo = _photo;
    final cover = _cover;
    final profileChanged = name != null || username != null || photo != null;
    if (!profileChanged && cover == null) {
      navigator.pop(false);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final account = ref.read(accountRepositoryProvider);
    var savingCover = false;
    try {
      UploadedFile? coverFile;
      if (cover != null && coverSavesToServer) {
        coverFile = await _uploadCover(cover);
        savingCover = true;
        await account.updateCoverPhoto(coverFile.id);
        savingCover = false;
      } else if (cover != null) {
        await ref.read(myDeviceCoverProvider.notifier).save(cover.file, extension: cover.extension);
      }
      final avatar = photo == null ? null : await _uploadPhoto(photo);
      if (profileChanged) {
        await account.updateProfile(name: name, username: username, avatarFileId: avatar?.id);
      }
      if (profileChanged || coverFile != null) {
        await ref.read(authSessionProvider.notifier).applyProfileChanges({
          'name': ?name,
          'username': ?username,
          if (avatar != null) 'avatar': {'id': avatar.id, 'fileUrl': avatar.fileUrl},
          if (coverFile != null)
            coverPhotoField: {'id': coverFile.id, 'fileUrl': coverFile.fileUrl},
        });
      }
      // Swiped away while saving: the save still lands, but this navigator
      // now belongs to the screen underneath.
      if (mounted) navigator.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (savingCover) {
          _failure = 'Couldn’t save your cover photo. ${errorMessage(e)}';
        } else if (username != null && e.message.toLowerCase().contains('username')) {
          _usernameError = errorMessage(e);
        } else {
          _failure = errorMessage(e);
        }
      });
    } on FileSystemException catch (e) {
      Log.warn('[Profile] Could not read the photo: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _failure = 'Could not read that image. Please choose it again.';
      });
    }
  }

  /// The photo as it will be: the one just picked, or the saved one.
  Widget _photoPreview(BuildContext context) {
    const size = 88.0;
    final name = _user?.displayName ?? '';
    final saved = ChummeAvatar(
      src: _user?.avatarUrl,
      initials: ChummeAvatar.initialsOf(name.isEmpty ? '?' : name),
      size: size,
    );
    final photo = _photo;
    if (photo == null) return saved;
    return ClipOval(
      child: Image.file(
        photo.file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
        errorBuilder: (_, _, _) => saved,
      ),
    );
  }

  /// The header as it will look: cover with the photo on its lower edge, as
  /// on the Profile tab. Each takes a tap to change it; the buttons below say
  /// the same to a screen reader.
  Widget _headerPreview(BuildContext context) {
    const coverHeight = 120.0;
    final ground = Theme.of(context).bottomSheetTheme.backgroundColor ?? ChummeColors.surfaceCard;
    return ExcludeSemantics(
      child: SizedBox(
        height: coverHeight + 48,
        child: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: coverHeight,
              child: GestureDetector(
                onTap: _saving ? null : _pickCover,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ChummeRadius.md),
                  child: ProfileCover(
                    url: _user?.coverUrl,
                    file: _cover?.file ?? ref.watch(myDeviceCoverProvider).value,
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: GestureDetector(
                onTap: _saving ? null : _pickPhoto,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: ground, shape: BoxShape.circle),
                  child: Padding(padding: const EdgeInsets.all(4), child: _photoPreview(context)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: ChummeSpace.s3,
        children: [
          Text('Edit profile', style: t.titleLarge),
          _headerPreview(context),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: ChummeSpace.s2,
            runSpacing: ChummeSpace.s2,
            children: [
              ChummeButton(
                label: 'Change cover',
                size: ChummeButtonSize.sm,
                variant: ChummeButtonVariant.secondary,
                onPressed: _saving ? null : _pickCover,
              ),
              ChummeButton(
                label: 'Change photo',
                size: ChummeButtonSize.sm,
                variant: ChummeButtonVariant.secondary,
                onPressed: _saving ? null : _pickPhoto,
              ),
            ],
          ),
          TextField(
            controller: _name,
            enabled: !_saving,
            maxLength: AuthLimits.maxName,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            decoration: InputDecoration(
              labelText: 'Name',
              hintText: 'Add your name',
              counterText: '',
              errorText: _nameError,
            ),
          ),
          TextField(
            controller: _username,
            enabled: !_saving,
            maxLength: AuthLimits.maxUsername,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_usernameError != null) setState(() => _usernameError = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Username',
              hintText: 'Add username',
              counterText: '',
              errorText: _usernameError,
              errorMaxLines: 3,
            ),
          ),
          if (_failure != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _failure!,
                style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ChummeButton(label: 'Save', loading: _saving, onPressed: _saving ? null : _submit),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_exception.dart';
import '../../../core/auth/app_user.dart';
import '../../../core/auth/auth_session.dart';
import '../../../core/files/device_files.dart';
import '../../../core/files/file_upload_repository.dart';
import '../../../core/logging/logger.dart';
import '../../../ds/tokens.dart';
import '../../../ds/widgets/widgets.dart';
import '../../auth/data/auth_validation.dart';
import '../../settings/data/account_repository.dart';

/// Change your photo, name and username. Returns true once saved. Port of RN
/// `modules/profile/components/EditProfileModal.tsx` with the save from
/// `app/(tabs)/profile.tsx`.
///
/// Changes from RN:
/// - Clearing your name is an error. RN dropped an empty name without a word
///   and closed as if it had saved.
/// - A username the server refuses shows on the Username field.
/// - Bio, Instagram and YouTube are left out. RN kept them in screen state
///   only and never drew a field for them.
/// - Saving again after a failure reuses the photo already uploaded.
Future<bool?> showEditProfileSheet(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => const _EditProfileForm(),
);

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

  /// A new photo, picked but not saved yet.
  PickedImage? _photo;

  /// [_photo] once uploaded, so a retry after a failed save doesn't send it
  /// up again.
  UploadedFile? _uploaded;

  @override
  void dispose() {
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  bool get _nameChanged => _name.text.trim() != (_user?.name ?? '').trim();
  bool get _usernameChanged => _username.text.trim() != (_user?.username ?? '');

  Future<void> _pickPhoto() async {
    final PickedImage? image;
    try {
      image = await ref.read(imagePickerDeviceProvider).pick();
    } on FormatException catch (e) {
      if (mounted) setState(() => _failure = e.message);
      return;
    } on Object catch (e) {
      // Without this a denied photo-library permission looks like a dead button.
      Log.warn('[Profile] Photo pick failed: $e');
      if (mounted) setState(() => _failure = 'Could not open your photo library.');
      return;
    }
    if (image == null || !mounted) return;
    setState(() {
      _photo = image;
      _uploaded = null;
      _failure = null;
    });
  }

  Future<UploadedFile> _uploadPhoto(PickedImage photo) async {
    final done = _uploaded;
    if (done != null) return done;
    final uploaded = await ref
        .read(fileUploadRepositoryProvider)
        .upload(
          photo.file,
          category: 'images',
          contentType: photo.contentType,
          filename: 'avatar.${photo.extension}',
        );
    _uploaded = uploaded;
    return uploaded;
  }

  Future<void> _submit() async {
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
    if (name == null && username == null && photo == null) {
      navigator.pop(false);
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final avatar = photo == null ? null : await _uploadPhoto(photo);
      await ref
          .read(accountRepositoryProvider)
          .updateProfile(name: name, username: username, avatarFileId: avatar?.id);
      await ref.read(authSessionProvider.notifier).applyProfileChanges({
        'name': ?name,
        'username': ?username,
        if (avatar != null) 'avatar': {'id': avatar.id, 'fileUrl': avatar.fileUrl},
      });
      // Swiped away while saving: the save still lands, but this navigator
      // now belongs to the screen underneath.
      if (mounted) navigator.pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (username != null && e.message.toLowerCase().contains('username')) {
          _usernameError = e.message;
        } else {
          _failure = e.message;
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
    const size = 96.0;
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

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(ChummeSpace.s5, 0, ChummeSpace.s5, ChummeSpace.s5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: ChummeSpace.s3,
          children: [
            Text('Edit profile', style: t.titleLarge),
            Center(
              child: Column(
                spacing: ChummeSpace.s2,
                children: [
                  // The button under it says the same to a screen reader.
                  ExcludeSemantics(
                    child: GestureDetector(
                      onTap: _saving ? null : _pickPhoto,
                      child: _photoPreview(context),
                    ),
                  ),
                  ChummeButton(
                    label: 'Change photo',
                    size: ChummeButtonSize.sm,
                    variant: ChummeButtonVariant.secondary,
                    onPressed: _saving ? null : _pickPhoto,
                  ),
                ],
              ),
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
                child: Text(_failure!, style: t.bodySmall?.copyWith(color: ChummePalette.coral400)),
              ),
            ChummeButton(label: 'Save', loading: _saving, onPressed: _saving ? null : _submit),
          ],
        ),
      ),
    );
  }
}

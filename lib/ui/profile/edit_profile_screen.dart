import 'package:material_ui/material_ui.dart';

import '../../data/profile.dart';
import '../checkout/checkout_components.dart';
import '../components/auth_components.dart';
import '../settings/settings_components.dart';
import 'profile_avatar.dart';

// Salva no servidor e devolve os erros por campo ("name", "email", "phone").
typedef SaveProfile = Future<Map<String, String>> Function({
  required String name,
  required String email,
  required String phone,
});

const _fields = [
  (
    key: 'name',
    label: 'Nome completo',
    hint: 'Seu nome',
    icon: Icons.person_outline_rounded,
    keyboard: TextInputType.name,
  ),
  (
    key: 'email',
    label: 'E-mail',
    hint: 'voce@email.com',
    icon: Icons.mail_outline_rounded,
    keyboard: TextInputType.emailAddress,
  ),
  (
    key: 'phone',
    label: 'Telefone',
    hint: '(11) 90000-0000',
    icon: Icons.call_outlined,
    keyboard: TextInputType.phone,
  ),
];

// Editar perfil: foto, nome, e-mail e telefone.
class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.profile,
    required this.savingPhoto,
    required this.onBack,
    required this.onSave,
    required this.onTakePhoto,
    required this.onRemovePhoto,
  });

  final Profile profile;
  final bool savingPhoto;
  final VoidCallback onBack;
  final SaveProfile onSave;
  final VoidCallback onTakePhoto;
  final VoidCallback onRemovePhoto;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _controllers = {
    'name': TextEditingController(text: widget.profile.name),
    'email': TextEditingController(text: widget.profile.email),
    'phone': TextEditingController(text: widget.profile.phone),
  };
  var _errors = <String, String>{};
  var _saving = false;

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _text(String key) => _controllers[key]!.text;

  Future<void> _save() async {
    if (_saving) return;
    final errors = validateProfile(
      name: _text('name'),
      email: _text('email'),
      phone: _text('phone'),
    );
    setState(() => _errors = errors);
    if (errors.isNotEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final result = await widget.onSave(
      name: _text('name'),
      email: _text('email'),
      phone: _text('phone'),
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _errors = result;
    });
    if (result.isEmpty) widget.onBack();
  }

  void _openPhotoSheet() {
    FocusScope.of(context).unfocus();
    showPhotoSheet(
      context,
      hasPhoto: widget.profile.hasPhoto,
      onTakePhoto: widget.onTakePhoto,
      onRemovePhoto: widget.onRemovePhoto,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(onBack: widget.onBack, onSave: _save),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
              children: [
                _EditableAvatar(
                  profile: widget.profile,
                  saving: widget.savingPhoto,
                  onTap: _openPhotoSheet,
                ),
                // 11 do protótipo, menos o respiro do botão.
                const SizedBox(height: 7),
                Center(
                  child: TextButton(
                    onPressed: _openPhotoSheet,
                    // Sem a altura mínima do botão, para o espaço ficar como
                    // no protótipo.
                    style: TextButton.styleFrom(
                      foregroundColor: colors.primary,
                      minimumSize: Size.zero,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Alterar foto'),
                  ),
                ),
                for (final field in _fields) ...[
                  const SizedBox(height: 20),
                  AuthField(
                    label: field.label,
                    controller: _controllers[field.key]!,
                    hint: field.hint,
                    icon: field.icon,
                    keyboardType: field.keyboard,
                    error: _errors[field.key],
                    textInputAction: field.key == 'phone'
                        ? TextInputAction.done
                        : TextInputAction.next,
                    onChanged: (_) {
                      if (_errors.containsKey(field.key)) {
                        setState(
                          () => _errors = {..._errors}..remove(field.key),
                        );
                      }
                    },
                    onSubmitted: field.key == 'phone' ? (_) => _save() : null,
                  ),
                ],
              ],
            ),
          ),
          CheckoutBottomBar(
            child: AuthSubmitButton(
              label: _saving ? 'Salvando...' : 'Salvar alterações',
              loading: _saving,
              onPressed: _save,
            ),
          ),
        ],
      ),
    );
  }
}

// Cabeçalho com voltar, título e "Salvar".
class _Header extends StatelessWidget {
  const _Header({required this.onBack, required this.onSave});

  final VoidCallback onBack;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(bottom: BorderSide(color: colors.outline)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 10, 13),
          child: Row(
            spacing: 12,
            children: [
              AuthBackButton(onPressed: onBack),
              Expanded(
                child: Text(
                  'Editar perfil',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: onSave,
                style: TextButton.styleFrom(
                  foregroundColor: colors.primary,
                  textStyle: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: const Text('Salvar'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Avatar grande com o selo da câmera no canto.
class _EditableAvatar extends StatelessWidget {
  const _EditableAvatar({
    required this.profile,
    required this.saving,
    required this.onTap,
  });

  final Profile profile;
  final bool saving;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Center(
      child: Semantics(
        container: true,
        button: true,
        label: saving ? 'Enviando foto' : 'Alterar foto do perfil',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox.square(
            dimension: 108,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProfileAvatar(
                  profile: profile,
                  size: 106,
                  radius: 34,
                  fontSize: 30,
                ),
                if (saving)
                  Container(
                    width: 106,
                    height: 106,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0x66000000),
                      borderRadius: BorderRadius.circular(34),
                    ),
                    child: const SizedBox.square(
                      dimension: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    ),
                  ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: colors.surface, width: 3),
                    ),
                    child: const Icon(
                      Icons.photo_camera_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Folha "Foto do perfil": tirar foto pela câmera ou remover a atual.
Future<void> showPhotoSheet(
  BuildContext context, {
  required bool hasPhoto,
  required VoidCallback onTakePhoto,
  required VoidCallback onRemovePhoto,
}) {
  final colors = Theme.of(context).colorScheme;

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.surface,
    barrierColor: const Color(0x73000000),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (sheetContext) {
      void pick(VoidCallback action) {
        Navigator.pop(sheetContext);
        action();
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: colors.outline,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'Foto do perfil',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _PhotoAction(
                icon: Icons.photo_camera_outlined,
                label: 'Tirar foto',
                onTap: () => pick(onTakePhoto),
              ),
              if (hasPhoto)
                _PhotoAction(
                  icon: Icons.delete_outline_rounded,
                  label: 'Remover foto',
                  danger: true,
                  onTap: () => pick(onRemovePhoto),
                ),
              OutlinedButton(
                onPressed: () => Navigator.pop(sheetContext),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: colors.onSurface,
                  side: BorderSide(color: colors.outline, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Cancelar'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _PhotoAction extends StatelessWidget {
  const _PhotoAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(17),
      side: BorderSide(color: colors.outline),
    );

    return Material(
      color: colors.surfaceContainerHighest,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            spacing: 12,
            children: [
              RowIcon(icon: icon, danger: danger),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: danger ? colors.error : colors.onSurface,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

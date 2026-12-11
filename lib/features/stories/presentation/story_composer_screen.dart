import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../application/story_providers.dart';
import '../domain/story.dart';
import 'widgets/story_style.dart';

/// Crear una historia de texto (sin [image]) o de foto con pie opcional.
class StoryComposerScreen extends ConsumerStatefulWidget {
  const StoryComposerScreen({super.key, this.image});

  final File? image;

  @override
  ConsumerState<StoryComposerScreen> createState() =>
      _StoryComposerScreenState();
}

class _StoryComposerScreenState extends ConsumerState<StoryComposerScreen> {
  final _text = TextEditingController();
  int _color = 0;
  StoryAudience _audience = StoryAudience.contacts;

  bool get _isImage => widget.image != null;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final StoryDraft draft = _isImage
        ? ImageStoryDraft(
            image: widget.image!,
            caption: _text.text,
            audience: _audience,
          )
        : TextStoryDraft(
            text: _text.text,
            backgroundColor: StoryBackgrounds.argb(
              StoryBackgrounds.colors[_color],
            ),
            audience: _audience,
          );
    // Se publica en segundo plano: la pestaña muestra el progreso.
    final controller = ref.read(storyControllerProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    final result = await controller.publish(draft);
    final text = switch (result) {
      Ok() => 'Historia publicada',
      Err(:final failure) => failure.message,
    };
    messenger.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pickAudience() async {
    final choice = await showActionSheet<StoryAudience>(
      context,
      title: '¿Quién puede ver esta historia?',
      actions: const [
        SheetAction(
          value: StoryAudience.contacts,
          label: 'Mis contactos',
          icon: Icons.people_outline_rounded,
        ),
        SheetAction(
          value: StoryAudience.everyone,
          label: 'Todos (también desde tu perfil)',
          icon: Icons.public_rounded,
        ),
      ],
    );
    if (choice != null) setState(() => _audience = choice);
  }

  @override
  Widget build(BuildContext context) {
    final background = _isImage
        ? AppColors.black
        : StoryBackgrounds.colors[_color];
    final foreground = StoryBackgrounds.foreground(background);
    final canPublish = _isImage || _text.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: foreground,
        title: Text(_isImage ? 'Historia con foto' : 'Historia de texto'),
        actions: [
          if (!_isImage)
            IconButton(
              tooltip: 'Cambiar color de fondo',
              icon: const Icon(Icons.palette_outlined),
              onPressed: () => setState(
                () => _color = (_color + 1) % StoryBackgrounds.colors.length,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _isImage
                  ? Image.file(widget.image!, fit: BoxFit.contain)
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        child: TextField(
                          controller: _text,
                          autofocus: true,
                          maxLines: null,
                          maxLength: Story.maxTextLength,
                          textAlign: TextAlign.center,
                          textCapitalization: TextCapitalization.sentences,
                          cursorColor: foreground,
                          style: storyTextStyle(
                            context,
                            _text.text,
                            foreground,
                          ),
                          decoration: InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            counterText: '',
                            hintText: 'Escribe algo…',
                            hintStyle: storyTextStyle(
                              context,
                              '',
                              foreground.withValues(alpha: 0.5),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            if (_isImage)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  0,
                ),
                child: AppTextField(
                  controller: _text,
                  hint: 'Añade un pie de foto…',
                  maxLines: 3,
                  minLines: 1,
                  maxLength: Story.maxTextLength,
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  ActionChip(
                    avatar: Icon(
                      _audience == StoryAudience.contacts
                          ? Icons.people_outline_rounded
                          : Icons.public_rounded,
                      size: 18,
                    ),
                    label: Text(
                      _audience == StoryAudience.contacts
                          ? 'Mis contactos'
                          : 'Todos',
                    ),
                    onPressed: _pickAudience,
                  ),
                  const Spacer(),
                  FloatingActionButton(
                    heroTag: null,
                    tooltip: 'Publicar',
                    onPressed: canPublish ? _publish : null,
                    // Sobre fondo lima, el botón pasa a negro.
                    backgroundColor: !canPublish
                        ? AppColors.greyMid
                        : (background == AppColors.lime
                              ? AppColors.black
                              : AppColors.lime),
                    foregroundColor: background == AppColors.lime
                        ? AppColors.lime
                        : AppColors.onLime,
                    child: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

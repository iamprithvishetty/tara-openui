/// OpenUI Lang for a round display: a tolerant streaming parser
/// ([parseOpenUiLang]), a renderer for eight round-native components
/// ([GenUiCard]), a controller for a streamed card's life ([GenUiController])
/// and an overlay that puts it on screen ([GenUiOverlay]).
///
/// What a card's buttons do is up to the app: pass an [OpenUiActionMapper]
/// that turns an `@Action(...)` into an [OpenUiCommand], and a runner that
/// carries it out.
library;

export 'src/actions.dart';
export 'src/arc_dial.dart';
export 'src/close_cross.dart';
export 'src/components.dart';
export 'src/controller.dart';
export 'src/drift_tolerant_tap.dart';
export 'src/openui_lang.dart';
export 'src/overlay.dart';
export 'src/round_theme.dart';

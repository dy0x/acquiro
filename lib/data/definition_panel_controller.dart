import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/reader_selection.dart';

enum DefinitionPanelSection {
  dictionary,
  audio,
  images,
  examples,
  explain,
  breakdown,
  translate,
  links,
}

class DefinitionPanelState {
  final ReaderSelection? selection;
  final bool isPanelOpen;
  final DefinitionPanelSection activeSection;

  const DefinitionPanelState({
    this.selection,
    this.isPanelOpen = false,
    this.activeSection = DefinitionPanelSection.dictionary,
  });

  DefinitionPanelState copyWith({
    ReaderSelection? selection,
    bool? isPanelOpen,
    DefinitionPanelSection? activeSection,
    bool clearSelection = false,
  }) {
    return DefinitionPanelState(
      selection: clearSelection ? null : (selection ?? this.selection),
      isPanelOpen: isPanelOpen ?? this.isPanelOpen,
      activeSection: activeSection ?? this.activeSection,
    );
  }
}

class DefinitionPanelController extends Notifier<DefinitionPanelState> {
  @override
  DefinitionPanelState build() => const DefinitionPanelState();

  void setSelection(ReaderSelection selection) {
    state = state.copyWith(selection: selection);
  }

  void openPanel([DefinitionPanelSection section = DefinitionPanelSection.dictionary]) {
    if (state.selection == null) return;
    state = state.copyWith(isPanelOpen: true, activeSection: section);
  }

  void setSection(DefinitionPanelSection section) {
    state = state.copyWith(activeSection: section);
  }

  void closePanel() {
    state = state.copyWith(isPanelOpen: false);
  }

  void clearSelection() {
    state = state.copyWith(clearSelection: true, isPanelOpen: false);
  }
}

final definitionPanelControllerProvider =
    NotifierProvider<DefinitionPanelController, DefinitionPanelState>(
        DefinitionPanelController.new);

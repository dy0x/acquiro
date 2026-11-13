import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/reader_selection.dart';

enum DefinitionPanelSection {
  dictionary,
  components,
  audio,
  images,
  examples,
  explain,
  breakdown,
  translate,
  links,
}

class DefinitionSelectionContext {
  final List<ReaderSelection> selections;
  final int selectedIndex;

  const DefinitionSelectionContext({
    required this.selections,
    required this.selectedIndex,
  }) : assert(selections.length > 0),
       assert(selectedIndex >= 0),
       assert(selectedIndex < selections.length);

  ReaderSelection get selection => selections[selectedIndex];
  bool get canSelectPrevious => selectedIndex > 0;
  bool get canSelectNext => selectedIndex < selections.length - 1;

  DefinitionSelectionContext copyWith({
    List<ReaderSelection>? selections,
    int? selectedIndex,
  }) {
    return DefinitionSelectionContext(
      selections: selections ?? this.selections,
      selectedIndex: selectedIndex ?? this.selectedIndex,
    );
  }
}

class DefinitionPanelState {
  final DefinitionSelectionContext? selectionContext;
  final bool isPanelOpen;
  final DefinitionPanelSection activeSection;

  const DefinitionPanelState({
    this.selectionContext,
    this.isPanelOpen = false,
    this.activeSection = DefinitionPanelSection.dictionary,
  });

  ReaderSelection? get selection => selectionContext?.selection;
  bool get canSelectPrevious => selectionContext?.canSelectPrevious ?? false;
  bool get canSelectNext => selectionContext?.canSelectNext ?? false;

  DefinitionPanelState copyWith({
    DefinitionSelectionContext? selectionContext,
    bool? isPanelOpen,
    DefinitionPanelSection? activeSection,
    bool clearSelection = false,
  }) {
    return DefinitionPanelState(
      selectionContext: clearSelection
          ? null
          : (selectionContext ?? this.selectionContext),
      isPanelOpen: isPanelOpen ?? this.isPanelOpen,
      activeSection: activeSection ?? this.activeSection,
    );
  }
}

class DefinitionPanelController extends Notifier<DefinitionPanelState> {
  @override
  DefinitionPanelState build() => const DefinitionPanelState();

  void setSelectionContext(DefinitionSelectionContext selectionContext) {
    state = state.copyWith(selectionContext: selectionContext);
  }

  void openPanel([
    DefinitionPanelSection section = DefinitionPanelSection.dictionary,
  ]) {
    if (state.selection == null) return;
    state = state.copyWith(isPanelOpen: true, activeSection: section);
  }

  void setSection(DefinitionPanelSection section) {
    state = state.copyWith(activeSection: section);
  }

  void selectPrevious() {
    final selectionContext = state.selectionContext;
    if (selectionContext == null || !selectionContext.canSelectPrevious) return;
    state = state.copyWith(
      selectionContext: selectionContext.copyWith(
        selectedIndex: selectionContext.selectedIndex - 1,
      ),
    );
  }

  void selectNext() {
    final selectionContext = state.selectionContext;
    if (selectionContext == null || !selectionContext.canSelectNext) return;
    state = state.copyWith(
      selectionContext: selectionContext.copyWith(
        selectedIndex: selectionContext.selectedIndex + 1,
      ),
    );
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
      DefinitionPanelController.new,
    );

import 'package:acquiro/services/glass_presenter.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('presenter requests and results cross the channel as plain maps', () {
    const alert = AlertRequest(
      title: 'Delete this recording?',
      message: 'This removes the transcript and cannot be undone.',
      actions: [
        PresenterAction(
          id: 'delete',
          title: 'Delete',
          style: PresenterActionStyle.destructive,
        ),
        PresenterAction(
          id: 'cancel',
          title: 'Cancel',
          style: PresenterActionStyle.cancel,
        ),
        PresenterAction(id: 'keep', title: 'Keep'),
      ],
      dark: true,
      tint: 0xFF112233,
    );
    expect(alert.toMap(), {
      'title': 'Delete this recording?',
      'message': 'This removes the transcript and cannot be undone.',
      'actions': [
        {'id': 'delete', 'title': 'Delete', 'style': 'destructive'},
        {'id': 'cancel', 'title': 'Cancel', 'style': 'cancel'},
        {'id': 'keep', 'title': 'Keep', 'style': 'default'},
      ],
      'dark': true,
      'tint': 0xFF112233,
    });

    const menu = MenuRequest(
      anchor: Rect.fromLTWH(10, 20, 200, 44),
      items: [
        PresenterMenuItem(id: 'zh-CN', title: 'Mandarin', selected: true),
        PresenterMenuItem(
          id: 'remove',
          title: 'Remove',
          symbol: 'trash',
          destructive: true,
        ),
      ],
      dark: false,
      tint: 0xFF000000,
    );
    expect(menu.toMap(), {
      'anchor': {'x': 10.0, 'y': 20.0, 'width': 200.0, 'height': 44.0},
      'items': [
        {
          'id': 'zh-CN',
          'title': 'Mandarin',
          'selected': true,
          'destructive': false,
        },
        {
          'id': 'remove',
          'title': 'Remove',
          'symbol': 'trash',
          'selected': false,
          'destructive': true,
        },
      ],
      'dark': false,
      'tint': 0xFF000000,
    });

    final chosen = PresenterResult.fromMap({
      'id': 'zh-HK',
      'openedVia': 'performPrimaryAction()',
    });
    expect(chosen, isA<PresenterChosen>());
    expect((chosen as PresenterChosen).id, 'zh-HK');
    expect(chosen.detail, 'opened via performPrimaryAction()');

    final cancelled = PresenterResult.fromMap({'cancelled': true});
    expect(cancelled, isA<PresenterCancelled>());
    expect(cancelled.toMap(), {'cancelled': true});

    final busy = PresenterResult.fromMap({'error': 'busy', 'detail': 'open'});
    expect(busy, isA<PresenterError>());
    expect((busy as PresenterError).code, 'busy');
    expect(busy.toMap(), {'error': 'busy', 'detail': 'open'});

    expect(PresenterResult.fromMap(null), isA<PresenterError>());
    expect(PresenterResult.fromMap({'surprise': 1}), isA<PresenterError>());
  });
}

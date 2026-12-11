import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

/// A row of buttons of which one is pressed, a switch between [options].
///
/// [name] names the group for a screen reader. [lead] and [trail] are
/// words before and after the buttons. [onSelect] hears the value of the
/// button that is clicked.
Component tabs<T>({
  required String name,
  required List<(T, String)> options,
  required T selected,
  required void Function(T value) onSelect,
  String? lead,
  String? trail,
}) => div(
  classes: 'tabs',
  attributes: {'role': 'group', 'aria-label': name},
  [
    if (lead != null) span(classes: 'tablabel', [.text(lead)]),
    for (final (value, text) in options)
      button(
        attributes: {'aria-pressed': '${value == selected}'},
        onClick: () => onSelect(value),
        [.text(text)],
      ),
    if (trail != null) span(classes: 'tablabel', [.text(trail)]),
  ],
);

/// A section of the page under [title], with [sub] as its lede.
///
/// A panel with an [id] keeps its place when the panels around it come
/// and go.
Component panel(
  String title, {
  required List<Component> children,
  String? id,
  String? sub,
}) => section(key: id == null ? null : ValueKey(id), classes: 'panel', id: id, [
  h2([.text(title)]),
  if (sub != null) note(sub),
  ...children,
]);

/// A paragraph of small print.
Component note(String text) => p(classes: 'sub', [.text(text)]);

/// A table that scrolls sideways in its panel. Each column of [head] has
/// a title and whether its cells hold numbers, which align right.
Component dataTable(
  List<(String title, bool number)> head,
  Iterable<List<String>> rows,
) => div(classes: 'tablewrap', [
  table([
    thead([
      tr([
        for (final (title, number) in head)
          th(classes: number ? 'n' : null, [.text(title)]),
      ]),
    ]),
    tbody([
      for (final row in rows)
        tr([
          for (final (index, cell) in row.indexed)
            td(classes: head[index].$2 ? 'n' : null, [.text(cell)]),
        ]),
    ]),
  ]),
]);

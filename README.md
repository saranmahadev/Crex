# Crex

A cricket app built with Flutter.

## Getting started

Requires Flutter 3.50.4 or newer (stable).

```sh
flutter pub get
flutter run
```

## Checks

```sh
dart format .
flutter analyze
flutter test
```

## Structure

```
lib/
  main.dart          entry point
  app/               root widget
  core/theme/        palette and ThemeData
  features/<name>/   one folder per feature
test/                mirrors lib/
```

## Palette

| Role       | Name               | Hex       |
|------------|--------------------|-----------|
| Primary    | Deep Cricket Green | `#0B1F17` |
| Secondary  | Forest Green       | `#172B22` |
| Accent     | Electric Lime      | `#B7F34A` |
| Surface    | White              | `#FFFFFF` |
| Background | Light              | `#F4F6F2` |

The accent is set as `colorScheme.tertiary`. It is too light for text on white,
so pair it with the primary green.

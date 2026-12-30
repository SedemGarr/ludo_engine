/// Checked reads for the `fromJson` constructors. Whatever is wrong with the
/// input, they throw a [FormatException], never a [TypeError], so a server can
/// treat bad input as an exception. Not exported.
library;

Never _bad(String what, Object? value) => throw FormatException('$what: $value');

/// [value] as an integer from [min] to [max]. Takes whole doubles too, as JSON
/// from JavaScript can give.
int asInt(Object? value, String name, {int? min, int? max}) {
  if (value is! num || !value.isFinite || value != value.truncateToDouble()) {
    _bad('$name should be a whole number', value);
  }
  final i = value.toInt();
  if ((min != null && i < min) || (max != null && i > max)) _bad('$name is out of range', value);
  return i;
}

/// The integer at [key], or [or] when it's missing. Without [or] it must be there.
int readInt(Map<String, Object?> json, String key, {int? or, int? min, int? max}) =>
    json[key] == null && or != null ? or : asInt(json[key], key, min: min, max: max);

/// The integer at [key], or null when it's missing.
int? readIntOrNull(Map<String, Object?> json, String key, {int? min, int? max}) =>
    json[key] == null ? null : asInt(json[key], key, min: min, max: max);

/// The boolean at [key], or [or] when it's missing.
bool readBool(Map<String, Object?> json, String key, {required bool or}) => switch (json[key]) {
  null => or,
  final bool b => b,
  final v => _bad('$key should be true or false', v),
};

/// The text at [key], or [or] when it's missing. Without [or] it must be there.
String readString(Map<String, Object?> json, String key, {String? or}) => switch (json[key]) {
  final String s => s,
  null when or != null => or,
  final v => _bad('$key should be text', v),
};

/// The value of [values] named at [key], or [or] when it's missing.
T readEnum<T extends Enum>(Map<String, Object?> json, String key, List<T> values, {required T or}) {
  final name = readString(json, key, or: or.name);
  for (final v in values) {
    if (v.name == name) return v;
  }
  _bad('Unknown $key', name);
}

/// [value] as a list.
List<Object?> asList(Object? value, String name) =>
    value is List<Object?> ? value : _bad('$name should be a list', value);

/// [value] as an unmodifiable list of integers from [min] to [max].
List<int> asInts(Object? value, String name, {int? min, int? max}) =>
    List.unmodifiable([for (final v in asList(value, name)) asInt(v, name, min: min, max: max)]);

/// The integers at [key], or none when it's missing.
List<int> readInts(Map<String, Object?> json, String key, {int? min, int? max}) =>
    json[key] == null ? const [] : asInts(json[key], key, min: min, max: max);

/// [value] as a JSON object.
Map<String, Object?> asObject(Object? value, String name) {
  if (value is! Map<Object?, Object?>) _bad('$name should be an object', value);
  return {for (final e in value.entries) '${e.key}': e.value};
}

/// The object at [key], whose keys are integers from 0 to [maxKey], or an
/// empty one when it's missing.
Map<int, Object?> readIndexed(Map<String, Object?> json, String key, {required int maxKey}) {
  if (json[key] == null) return const {};
  return {
    for (final e in asObject(json[key], key).entries)
      asInt(int.tryParse(e.key), '$key key', min: 0, max: maxKey): e.value,
  };
}

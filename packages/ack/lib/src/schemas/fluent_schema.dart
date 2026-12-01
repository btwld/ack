part of 'schema.dart';

/// Provides a fluent builder API for schemas with a strongly-typed `copyWith`.
///
/// `FluentSchema` is used by primitives and composites that return their own
/// concrete type from `copyWith`.
mixin FluentSchema<
  Boundary extends Object,
  Runtime extends Object,
  Schema extends AckSchema<Boundary, Runtime>
>
    on AckSchema<Boundary, Runtime> {
  /// Returns a copy of this schema with the given fields replaced.
  Schema copyWith({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Runtime>>? constraints,
    List<Refinement<Runtime>>? refinements,
  });

  @override
  Schema withRuntimeConfig({
    bool? isNullable,
    bool? isOptional,
    String? description,
    List<Constraint<Runtime>>? constraints,
    List<Refinement<Runtime>>? refinements,
  }) {
    return copyWith(
      isNullable: isNullable,
      isOptional: isOptional,
      description: description,
      constraints: constraints,
      refinements: refinements,
    );
  }

  /// Marks the schema as nullable.
  @override
  Schema nullable({bool value = true}) {
    if (isNullable == value) return this as Schema;
    return copyWith(isNullable: value);
  }

  /// Marks the schema as optional so the field can be omitted from an object.
  @override
  Schema optional({bool value = true}) {
    if (isOptional == value) return this as Schema;
    return copyWith(isOptional: value);
  }

  /// Sets the description for the schema.
  @override
  Schema describe(String description) => copyWith(description: description);

  /// Adds a validation constraint to the schema.
  @internal
  @override
  Schema withConstraint(Constraint<Runtime> constraint) =>
      withConstraints([constraint]);

  /// Adds a list of validation constraints to the schema.
  @internal
  @override
  Schema withConstraints(List<Constraint<Runtime>> newConstraints) {
    newConstraints.forEach(_requireValidator);
    return copyWith(constraints: [...constraints, ...newConstraints]);
  }

  /// Adds a custom validation check that runs after all other validations.
  @override
  Schema refine(
    bool Function(Runtime value) validate, {
    String message = 'The value did not pass the custom validation.',
  }) {
    final newRefinement = (validate: validate, message: message);

    return copyWith(refinements: [...refinements, newRefinement]);
  }

  /// Adds a raw [constraint] to the schema.
  @override
  Schema constrain(Constraint<Runtime> constraint, {String? message}) =>
      super.constrain(constraint, message: message) as Schema;
}

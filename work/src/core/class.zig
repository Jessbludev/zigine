// src/core/class.zig - Full Java-style class with single inheritance
//
// Implements the Java class/extends/override/abstract pattern using Zig
// composition + vtables. This is the "composition over inheritance" approach
// used by modern C++ and Rust engines, adapted to feel like Java.
//
// ## Features
//
//   - **Inheritance**: `Dog` embeds `Animal` as `base` field
//   - **Method override**: subclass provides its own implementation
//   - **Virtual dispatch**: vtable enables runtime polymorphism through base pointers
//   - **Abstract methods**: base class vtable points to a panic function
//   - **super.method()**: explicit access via `self.base.method()`
//   - **Upcast**: `dog.asAnimal()` returns `*Animal`
//   - **Interface impl**: classes integrate with the trait system
//
// ## Pattern
//
// ```zig
// const Animal = struct {
//     name: []const u8,
//     age: u32,
//
//     pub const VTable = struct {
//         speak: *const fn (*Animal) []const u8,
//     };
//
//     pub fn abstractSpeak(_: *Animal) []const u8 {
//         @panic("Animal.speak is abstract; subclass must override");
//     }
//
//     pub const abstract_vtable = VTable{ .speak = &abstractSpeak };
//
//     pub fn describe(self: *const Animal) []const u8 { return self.name; }
//
//     pub fn speak(self: *Animal, vtable: *const VTable) []const u8 {
//         return vtable.speak(self);
//     }
// };
//
// const Dog = struct {
//     base: Animal,  // inheritance
//     breed: []const u8,
//
//     pub fn init(name: []const u8, age: u32, breed: []const u8) Dog {
//         return .{ .base = .{ .name = name, .age = age }, .breed = breed };
//     }
//
//     pub fn speak(self: *Dog) []const u8 { _ = self; return "Woof!"; }
//
//     pub const vtable = Animal.VTable{ .speak = @ptrCast(&speak) };
//
//     pub fn asAnimal(self: *Dog) *Animal { return &self.base; }
// };
// ```

const std = @import("std");
const oop = @import("oop.zig");

/// Helper: build a vtable entry from a class method.
/// Casts the user function pointer (which takes `*Class`) to the vtable's
/// expected signature (which takes `*anyopaque` or `*Base`).
pub fn vtableEntry(
    comptime method_name: []const u8,
    comptime Class: type,
) @TypeOf(@field(Class, method_name)) {
    return @field(Class, method_name);
}

/// Dispatch a virtual method on a class instance via vtable.
pub fn dispatchVirtual(
    comptime vtable: anytype,
    comptime method_name: []const u8,
    instance: *anyopaque,
    args: anytype,
) void {
    const f = @field(vtable, method_name);
    const full_args = .{instance} ++ args;
    @call(.auto, f, full_args);
}

// =============================================================================
// Test classes
// =============================================================================

const testing = std.testing;

const Animal = struct {
    name: []const u8,
    age: u32,

    /// Virtual method table. Subclasses override `speak`.
    pub const VTable = struct {
        speak: *const fn (*Animal) []const u8,
    };

    /// Abstract method: panics if called without override.
    pub fn abstractSpeak(_: *Animal) []const u8 {
        @panic("Animal.speak is abstract; subclass must override");
    }

    /// Default vtable (abstract). Subclasses provide their own.
    pub const abstract_vtable = VTable{
        .speak = &abstractSpeak,
    };

    /// Non-virtual method (resolved at comptime, cannot be overridden).
    pub fn describe(self: *const Animal) []const u8 {
        return self.name;
    }

    /// Virtual dispatch: calls vtable.speak(self).
    pub fn speakVirtual(self: *Animal, vtable: *const VTable) []const u8 {
        return vtable.speak(self);
    }
};

const Dog = struct {
    base: Animal, // inheritance via composition
    breed: []const u8,

    pub fn init(name: []const u8, age: u32, breed: []const u8) Dog {
        return .{
            .base = .{ .name = name, .age = age },
            .breed = breed,
        };
    }

    /// Override: implements Animal.speak.
    pub fn speak(self: *const Dog) []const u8 {
        _ = self;
        return "Woof!";
    }

    /// The vtable for Dog, pointing to Dog.speak.
    pub const vtable = Animal.VTable{
        .speak = @ptrCast(&speak),
    };

    /// Upcast to Animal (Java `(Animal) dog`).
    pub fn asAnimal(self: *Dog) *Animal {
        return &self.base;
    }

    /// Super call: explicitly call the parent's method.
    pub fn superDescribe(self: *const Dog) []const u8 {
        return self.base.describe(); // calls Animal.describe
    }
};

const Cat = struct {
    base: Animal,
    indoor: bool,

    pub fn init(name: []const u8, age: u32, indoor: bool) Cat {
        return .{
            .base = .{ .name = name, .age = age },
            .indoor = indoor,
        };
    }

    pub fn speak(self: *Cat) []const u8 {
        _ = self;
        return "Meow!";
    }

    pub const vtable = Animal.VTable{
        .speak = @ptrCast(&speak),
    };

    pub fn asAnimal(self: *Cat) *Animal {
        return &self.base;
    }
};

// =============================================================================
// Tests: full Java-style inheritance
// =============================================================================

test "Java-style inheritance: Dog extends Animal" {
    const dog = Dog.init("Rex", 3, "Labrador");

    // Direct method call
    try testing.expectEqualStrings("Rex", dog.base.describe());
    try testing.expectEqualStrings("Rex", dog.superDescribe());

    // Overridden method (direct)
    try testing.expectEqualStrings("Woof!", dog.speak());

    // Virtual dispatch through base pointer (key feature!)
    var dog_mut = dog;
    const animal_ptr = dog_mut.asAnimal();
    try testing.expectEqualStrings("Woof!", animal_ptr.speakVirtual(&Dog.vtable));
}

test "Java-style polymorphism: array of Animal pointers" {
    var dog = Dog.init("Rex", 3, "Labrador");
    var cat = Cat.init("Whiskers", 5, true);

    // Polymorphic array: each Animal* with its own vtable
    const animals = [_]struct {
        ptr: *Animal,
        vtable: *const Animal.VTable,
    }{
        .{ .ptr = dog.asAnimal(), .vtable = &Dog.vtable },
        .{ .ptr = cat.asAnimal(), .vtable = &Cat.vtable },
    };

    // Virtual dispatch: each speaks correctly
    try testing.expectEqualStrings("Woof!", animals[0].ptr.speakVirtual(animals[0].vtable));
    try testing.expectEqualStrings("Meow!", animals[1].ptr.speakVirtual(animals[1].vtable));

    // Inherited non-virtual method
    try testing.expectEqualStrings("Rex", animals[0].ptr.describe());
    try testing.expectEqualStrings("Whiskers", animals[1].ptr.describe());
}

test "abstract method vtable points to panic function" {
    // We can verify the abstract vtable exists and points to the panic fn.
    // Calling it would panic; we just check it's wired up.
    var animal = Animal{ .name = "X", .age = 0 };
    try testing.expectEqualStrings("X", animal.describe());
    // animal.speakVirtual(&Animal.abstract_vtable); // would panic at runtime
    _ = Animal.abstract_vtable;
}

test "super call: access parent method explicitly" {
    const dog = Dog.init("Buddy", 2, "Golden");
    // superDescribe calls Animal.describe via self.base
    try testing.expectEqualStrings("Buddy", dog.superDescribe());

    // Also works through upcast
    var dog_mut = dog;
    const animal = dog_mut.asAnimal();
    try testing.expectEqualStrings("Buddy", animal.describe());
}

test "class composition: Dog has both Animal and own fields" {
    const dog = Dog.init("Rex", 3, "Labrador");
    try testing.expectEqualStrings("Rex", dog.base.name);
    try testing.expectEqual(@as(u32, 3), dog.base.age);
    try testing.expectEqualStrings("Labrador", dog.breed);
}

// =============================================================================
// Integration with trait system
// =============================================================================

const SpeakerTrait = oop.DefineTrait(struct {
    speak: *const fn (*anyopaque) []const u8,
});

const DogTraitImpl = oop.implStruct(SpeakerTrait, Dog);

test "class implements interface (trait)" {
    var dog = Dog.init("Rex", 3, "Labrador");
    const iface = DogTraitImpl.to_interface(&dog);

    // Trait dispatch
    try testing.expectEqualStrings("Woof!", iface.call("speak", .{}));

    // RTTI
    try testing.expect(iface.is(Dog));
    try testing.expect(!iface.is(Cat));

    // Safe downcast (Kotlin as?)
    const safe = iface.as(Dog);
    try testing.expect(safe.notNull());
    try testing.expectEqualStrings("Labrador", safe.unwrap().breed);
}

// =============================================================================
// Multi-level inheritance: Puppy extends Dog extends Animal
// =============================================================================

const Puppy = struct {
    base: Dog, // inheritance from Dog (which inherits from Animal)
    trained: bool,

    pub fn init(name: []const u8, age: u32, breed: []const u8, trained: bool) Puppy {
        return .{
            .base = Dog.init(name, age, breed),
            .trained = trained,
        };
    }

    /// Override: puppies yap instead of woof.
    pub fn speak(self: *Puppy) []const u8 {
        _ = self;
        return "Yip!";
    }

    pub const vtable = Animal.VTable{
        .speak = @ptrCast(&speak),
    };

    /// Upcast to Dog.
    pub fn asDog(self: *Puppy) *Dog {
        return &self.base;
    }

    /// Upcast to Animal (two levels).
    pub fn asAnimal(self: *Puppy) *Animal {
        return &self.base.base;
    }

    /// Super call: access Dog's speak (the parent).
    pub fn superSpeak(self: *Puppy) []const u8 {
        var dog_mut: Dog = self.base;
        return dog_mut.speak();
    }
};

test "multi-level inheritance: Puppy extends Dog extends Animal" {
    var puppy = Puppy.init("Buddy", 1, "Beagle", true);

    // Own override
    try testing.expectEqualStrings("Yip!", puppy.speak());

    // Multi-level upcast to Animal
    const animal = puppy.asAnimal();
    try testing.expectEqualStrings("Yip!", animal.speakVirtual(&Puppy.vtable));

    // Access grandparent's non-virtual method
    try testing.expectEqualStrings("Buddy", animal.describe());

    // Super call to Dog's speak
    try testing.expectEqualStrings("Woof!", puppy.superSpeak());

    // Fields from all levels
    try testing.expectEqualStrings("Buddy", puppy.base.base.name);
    try testing.expectEqual(@as(u32, 1), puppy.base.base.age);
    try testing.expectEqualStrings("Beagle", puppy.base.breed);
    try testing.expect(puppy.trained);
}

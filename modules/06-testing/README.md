# Module 06 — Testing

Move has first-class testing support built into the compiler and CLI. No external test frameworks are needed — unlike Solidity, where you typically reach for Hardhat, Foundry, or Truffle.

## Test Annotations

| Annotation | Purpose |
|------------|---------|
| `#[test]` | Marks a function as a test case |
| `#[test_only]` | Marks a module, struct, function, or `use` as test-only (stripped from production builds) |
| `#[expected_failure]` | Test passes only if the function aborts |
| `#[expected_failure(abort_code = <module>::<CONST>)]` | Test passes only if it aborts with a specific error code |

```move
#[test]
fun test_basic_assertion() {
    assert!(1 + 1 == 2);
}

#[test]
#[expected_failure]
fun test_abort() {
    abort 42
}
```

## Test-Only Code

The `#[test_only]` attribute ensures code is compiled only during testing. Use it for:
- Test helper functions
- Mock constructors
- Test-specific imports

```move
#[test_only]
public fun create_for_testing(ctx: &mut TxContext): MyObject {
    MyObject { id: object::new(ctx), value: 0 }
}
```

This pattern is common in production Move code — modules expose `#[test_only]` constructors so test modules can create instances without going through the full `init` flow.

## Integration Tests with `test_scenario`

For testing object transfers, shared objects, and multi-party transactions, Sui provides `test_scenario` — a simulation of the transaction lifecycle:

```move
use sui::test_scenario;

#[test]
fun test_multi_party() {
    let admin = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(admin);

    // Transaction 1 (as admin): create an object
    {
        create_something(test_scenario::ctx(&mut scenario));
    };

    // Transaction 2 (as user): interact with the object
    test_scenario::next_tx(&mut scenario, user);
    {
        let shared = test_scenario::take_shared<MySharedObject>(&scenario);
        // ... do something
        test_scenario::return_shared(shared);
    };

    test_scenario::end(scenario);
}
```

Key APIs:
- `test_scenario::begin(sender)` — start a new scenario
- `test_scenario::next_tx(&mut scenario, sender)` — advance to next transaction
- `test_scenario::take_from_sender<T>(&scenario)` — take an owned object
- `test_scenario::take_shared<T>(&scenario)` — take a shared object
- `test_scenario::take_immutable<T>(&scenario)` — take an immutable object
- `test_scenario::return_to_sender(&scenario, obj)` — return an owned object
- `test_scenario::return_shared(obj)` — return a shared object
- `test_scenario::return_immutable(obj)` — return an immutable object
- `test_scenario::end(scenario)` — finalize (aborts if objects are orphaned)

> **🔶 Aptos**: Does not have `test_scenario`. Instead, tests use `#[test(account = @0x1)]` to inject signer arguments, and `move_to`/`borrow_global` for storage operations. Testing patterns are closer to direct function calls.

## Testing Clock and Time

```move
use sui::clock;

#[test]
fun test_time_based_logic() {
    let ctx = &mut tx_context::dummy();
    let mut clock = clock::create_for_testing(ctx);

    clock::set_for_testing(&mut clock, 1000); // set timestamp to 1000ms
    assert!(clock::timestamp_ms(&clock) == 1000);

    clock::increment_for_testing(&mut clock, 500); // advance by 500ms
    assert!(clock::timestamp_ms(&clock) == 1500);

    clock::destroy_for_testing(clock);
}
```

## CLI Flags

```bash
# Run all tests
sui move test

# Run tests matching a name
sui move test -f test_transfer

# Run with coverage report
sui move test --coverage

# Show gas statistics
sui move test --statistics

# Print global state on failure (debugging)
sui move test -g
```

## Coverage

```bash
sui move test --coverage
sui move coverage summary    # print summary
sui move coverage source     # annotate source with coverage markers
```

Move coverage tracks which bytecode instructions were executed during tests. Aim for high coverage on critical paths (token operations, access control, state transitions).

## Formal Verification (Move Prover)

> **🔶 Aptos**: The Move Prover is available for Aptos Move and provides mathematical proof that your code satisfies formal specifications. It goes beyond testing by proving properties hold for **all** possible inputs.
>
> ```move
> spec module {
>     spec transfer {
>         aborts_if amount > balance;
>         ensures balance == old(balance) - amount;
>     }
> }
> ```
>
> Run with `aptos move prove`. See [Move Prover documentation](https://aptos.dev/en/build/smart-contracts/prover).

## Source Code

See [`sources/testable.move`](sources/testable.move) for a module designed with testability in mind, and [`tests/testing_tests.move`](tests/testing_tests.move) for comprehensive test patterns.

## References

- [Sui Move — Testing](https://docs.sui.io/guides/developer/first-app/build-test)
- [The Move Book — Testing](https://move-book.com/guides/testing.html)
- [Move Reference — Unit Tests](https://move-language.github.io/move/unit-testing.html)
- [Aptos Move Prover](https://aptos.dev/en/build/smart-contracts/prover)
- [SlowMist — Auditing Move Contracts](https://slowmist.medium.com/)

---

← [Module 05 — Module Design Patterns](../05-module-patterns/) · [Module 07 — Token Standards →](../07-token-standards/)

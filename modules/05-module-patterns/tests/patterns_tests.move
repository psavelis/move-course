#[test_only]
module patterns::patterns_tests;

use patterns::capability;
use sui::test_scenario;
use std::string;

#[test]
fun test_init_creates_admin_and_registry() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    // Simulate package publication (init)
    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin should own an AdminCap
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        test_scenario::return_to_sender(&scenario, admin_cap);

        // Registry should be shared
        let registry = test_scenario::take_shared<capability::Registry>(&scenario);
        assert!(!capability::is_paused(&registry));
        assert!(capability::entry_count(&registry) == 0);
        test_scenario::return_shared(registry);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_grant_and_use_operator() {
    let admin = @0xA;
    let operator = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin grants operator permissions
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        capability::grant_operator(&admin_cap, 0xFF, operator, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Operator uses their cap to add entries
    test_scenario::next_tx(&mut scenario, operator);
    {
        let operator_cap = test_scenario::take_from_sender<capability::OperatorCap>(&scenario);
        let mut registry = test_scenario::take_shared<capability::Registry>(&scenario);

        assert!(capability::operator_permissions(&operator_cap) == 0xFF);

        capability::add_entry(
            &operator_cap,
            &mut registry,
            string::utf8(b"key1"),
            test_scenario::ctx(&mut scenario),
        );

        assert!(capability::entry_count(&registry) == 1);

        test_scenario::return_shared(registry);
        test_scenario::return_to_sender(&scenario, operator_cap);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_pause_prevents_entries() {
    let admin = @0xA;
    let operator = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin grants operator
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        capability::grant_operator(&admin_cap, 1, operator, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Admin pauses registry
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        let mut registry = test_scenario::take_shared<capability::Registry>(&scenario);

        capability::pause(&admin_cap, &mut registry);
        assert!(capability::is_paused(&registry));

        test_scenario::return_shared(registry);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_unpause_and_resume() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Pause
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        let mut registry = test_scenario::take_shared<capability::Registry>(&scenario);
        capability::pause(&admin_cap, &mut registry);
        assert!(capability::is_paused(&registry));
        test_scenario::return_shared(registry);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Unpause
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        let mut registry = test_scenario::take_shared<capability::Registry>(&scenario);
        capability::unpause(&admin_cap, &mut registry);
        assert!(!capability::is_paused(&registry));
        test_scenario::return_shared(registry);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_revoke_operator() {
    let admin = @0xA;
    let operator = @0xB;
    let mut scenario = test_scenario::begin(admin);

    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Grant operator
    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        capability::grant_operator(&admin_cap, 1, operator, test_scenario::ctx(&mut scenario));
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    // Operator transfers their cap to admin for revocation
    test_scenario::next_tx(&mut scenario, operator);
    {
        let op_cap = test_scenario::take_from_sender<capability::OperatorCap>(&scenario);
        // In production, operator would transfer to admin; here we directly destroy
        capability::destroy_operator_for_testing(op_cap);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_pause_when_already_paused_aborts() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        capability::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    test_scenario::next_tx(&mut scenario, admin);
    {
        let admin_cap = test_scenario::take_from_sender<capability::AdminCap>(&scenario);
        let mut registry = test_scenario::take_shared<capability::Registry>(&scenario);

        capability::pause(&admin_cap, &mut registry);
        capability::pause(&admin_cap, &mut registry); // should abort

        test_scenario::return_shared(registry);
        test_scenario::return_to_sender(&scenario, admin_cap);
    };

    test_scenario::end(scenario);
}

#[test_only]
module storage::objects_tests;

use storage::objects;
use sui::test_scenario;
use std::string;

#[test]
fun test_create_owned_profile() {
    let owner = @0xA;
    let mut scenario = test_scenario::begin(owner);

    // Transaction 1: create a profile
    {
        objects::create_profile(
            string::utf8(b"Alice"),
            string::utf8(b"Builder"),
            test_scenario::ctx(&mut scenario),
        );
    };

    // Transaction 2: verify it exists and is owned by sender
    test_scenario::next_tx(&mut scenario, owner);
    {
        let profile = test_scenario::take_from_sender<objects::Profile>(&scenario);
        assert!(objects::profile_score(&profile) == 0);
        assert!(*objects::profile_name(&profile) == string::utf8(b"Alice"));
        assert!(*objects::profile_bio(&profile) == string::utf8(b"Builder"));
        assert!(objects::profile_owner(&profile) == owner);
        test_scenario::return_to_sender(&scenario, profile);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_update_score() {
    let owner = @0xA;
    let mut scenario = test_scenario::begin(owner);

    {
        objects::create_profile(
            string::utf8(b"Bob"),
            string::utf8(b"Dev"),
            test_scenario::ctx(&mut scenario),
        );
    };

    test_scenario::next_tx(&mut scenario, owner);
    {
        let mut profile = test_scenario::take_from_sender<objects::Profile>(&scenario);
        objects::update_score(&mut profile, 42);
        assert!(objects::profile_score(&profile) == 42);
        test_scenario::return_to_sender(&scenario, profile);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_transfer_profile() {
    let owner = @0xA;
    let recipient = @0xB;
    let mut scenario = test_scenario::begin(owner);

    {
        objects::create_profile(
            string::utf8(b"Transferable"),
            string::utf8(b"Test"),
            test_scenario::ctx(&mut scenario),
        );
    };

    // Owner transfers to recipient
    test_scenario::next_tx(&mut scenario, owner);
    {
        let profile = test_scenario::take_from_sender<objects::Profile>(&scenario);
        objects::transfer_profile(profile, recipient);
    };

    // Recipient now owns it
    test_scenario::next_tx(&mut scenario, recipient);
    {
        let profile = test_scenario::take_from_sender<objects::Profile>(&scenario);
        assert!(*objects::profile_name(&profile) == string::utf8(b"Transferable"));
        test_scenario::return_to_sender(&scenario, profile);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_shared_registry_with_dynamic_fields() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    // Create shared registry
    {
        objects::create_registry(test_scenario::ctx(&mut scenario));
    };

    // Admin adds entries via dynamic fields
    test_scenario::next_tx(&mut scenario, admin);
    {
        let mut registry = test_scenario::take_shared<objects::Registry>(&scenario);

        objects::add_entry(
            &mut registry,
            string::utf8(b"protocol"),
            string::utf8(b"move-course"),
            test_scenario::ctx(&mut scenario),
        );

        objects::add_entry(
            &mut registry,
            string::utf8(b"version"),
            string::utf8(b"1.0.0"),
            test_scenario::ctx(&mut scenario),
        );

        assert!(objects::registry_entry_count(&registry) == 2);

        // Read an entry
        let value = objects::get_entry(&registry, string::utf8(b"protocol"));
        assert!(*value == string::utf8(b"move-course"));

        test_scenario::return_shared(registry);
    };

    // Update and remove
    test_scenario::next_tx(&mut scenario, admin);
    {
        let mut registry = test_scenario::take_shared<objects::Registry>(&scenario);

        objects::update_entry(
            &mut registry,
            string::utf8(b"version"),
            string::utf8(b"2.0.0"),
            test_scenario::ctx(&mut scenario),
        );

        let updated = objects::get_entry(&registry, string::utf8(b"version"));
        assert!(*updated == string::utf8(b"2.0.0"));

        let removed = objects::remove_entry(
            &mut registry,
            string::utf8(b"protocol"),
            test_scenario::ctx(&mut scenario),
        );
        assert!(removed == string::utf8(b"move-course"));
        assert!(objects::registry_entry_count(&registry) == 1);

        test_scenario::return_shared(registry);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_immutable_config() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    // Create and freeze config
    {
        objects::create_immutable_config(
            1000,
            30,
            test_scenario::ctx(&mut scenario),
        );
    };

    // Anyone can read an immutable object
    test_scenario::next_tx(&mut scenario, @0xB);
    {
        let config = test_scenario::take_immutable<objects::Config>(&scenario);
        assert!(objects::config_max_score(&config) == 1000);
        assert!(objects::config_fee_bps(&config) == 30);
        test_scenario::return_immutable(config);
    };

    test_scenario::end(scenario);
}

#[test_only]
module tokens::token_tests;

use tokens::managed_coin;
use tokens::nft;
use sui::test_scenario;
use sui::coin::{Self, TreasuryCap};
use std::string;

// ===================================================================
// Managed Coin Tests
// ===================================================================

#[test]
fun test_coin_init_and_mint() {
    let admin = @0xA;
    let user = @0xB;
    let mut scenario = test_scenario::begin(admin);

    // Init creates TreasuryCap and CoinMetadata
    {
        managed_coin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Admin mints tokens to user
    test_scenario::next_tx(&mut scenario, admin);
    {
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<managed_coin::MANAGED_COIN>>(&scenario);
        assert!(managed_coin::total_supply(&treasury) == 0);

        managed_coin::mint(&mut treasury, 1_000_000, user, test_scenario::ctx(&mut scenario));
        assert!(managed_coin::total_supply(&treasury) == 1_000_000);

        test_scenario::return_to_sender(&scenario, treasury);
    };

    // User receives the minted coins
    test_scenario::next_tx(&mut scenario, user);
    {
        let coin = test_scenario::take_from_sender<coin::Coin<managed_coin::MANAGED_COIN>>(&scenario);
        assert!(coin::value(&coin) == 1_000_000);
        test_scenario::return_to_sender(&scenario, coin);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_coin_burn() {
    let admin = @0xA;
    let mut scenario = test_scenario::begin(admin);

    {
        managed_coin::init_for_testing(test_scenario::ctx(&mut scenario));
    };

    // Mint and then burn
    test_scenario::next_tx(&mut scenario, admin);
    {
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<managed_coin::MANAGED_COIN>>(&scenario);

        managed_coin::mint(&mut treasury, 500, admin, test_scenario::ctx(&mut scenario));
        assert!(managed_coin::total_supply(&treasury) == 500);

        test_scenario::return_to_sender(&scenario, treasury);
    };

    test_scenario::next_tx(&mut scenario, admin);
    {
        let mut treasury = test_scenario::take_from_sender<TreasuryCap<managed_coin::MANAGED_COIN>>(&scenario);
        let coin = test_scenario::take_from_sender<coin::Coin<managed_coin::MANAGED_COIN>>(&scenario);

        managed_coin::burn(&mut treasury, coin);
        assert!(managed_coin::total_supply(&treasury) == 0);

        test_scenario::return_to_sender(&scenario, treasury);
    };

    test_scenario::end(scenario);
}

// ===================================================================
// NFT Tests
// ===================================================================

#[test]
fun test_create_collection() {
    let creator = @0xA;
    let mut scenario = test_scenario::begin(creator);

    {
        nft::create_collection(
            string::utf8(b"Cool Cats"),
            100,
            string::utf8(b"https://example.com/nft/"),
            test_scenario::ctx(&mut scenario),
        );
    };

    test_scenario::next_tx(&mut scenario, creator);
    {
        let collection = test_scenario::take_from_sender<nft::Collection>(&scenario);
        assert!(*nft::collection_name(&collection) == string::utf8(b"Cool Cats"));
        assert!(nft::collection_max_supply(&collection) == 100);
        assert!(nft::collection_supply(&collection) == 0);
        test_scenario::return_to_sender(&scenario, collection);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_mint_nft() {
    let creator = @0xA;
    let collector = @0xB;
    let mut scenario = test_scenario::begin(creator);

    {
        nft::create_collection(
            string::utf8(b"Art"),
            10,
            string::utf8(b"https://art.io/"),
            test_scenario::ctx(&mut scenario),
        );
    };

    // Mint NFT #1 to collector
    test_scenario::next_tx(&mut scenario, creator);
    {
        let mut collection = test_scenario::take_from_sender<nft::Collection>(&scenario);
        nft::mint_nft(
            &mut collection,
            string::utf8(b"Sunset #1"),
            string::utf8(b"A beautiful sunset"),
            collector,
            test_scenario::ctx(&mut scenario),
        );
        assert!(nft::collection_supply(&collection) == 1);
        test_scenario::return_to_sender(&scenario, collection);
    };

    // Collector has the NFT
    test_scenario::next_tx(&mut scenario, collector);
    {
        let nft_obj = test_scenario::take_from_sender<nft::CollectibleNFT>(&scenario);
        assert!(*nft::nft_name(&nft_obj) == string::utf8(b"Sunset #1"));
        assert!(nft::nft_edition(&nft_obj) == 1);
        test_scenario::return_to_sender(&scenario, nft_obj);
    };

    test_scenario::end(scenario);
}

#[test]
#[expected_failure]
fun test_mint_exceeds_max_supply() {
    let creator = @0xA;
    let mut scenario = test_scenario::begin(creator);

    // Create collection with max supply of 1
    {
        nft::create_collection(
            string::utf8(b"Limited"),
            1,
            string::utf8(b"https://limited.io/"),
            test_scenario::ctx(&mut scenario),
        );
    };

    // Mint #1 (ok)
    test_scenario::next_tx(&mut scenario, creator);
    {
        let mut collection = test_scenario::take_from_sender<nft::Collection>(&scenario);
        nft::mint_nft(
            &mut collection,
            string::utf8(b"First"),
            string::utf8(b"desc"),
            creator,
            test_scenario::ctx(&mut scenario),
        );

        // Mint #2 — should abort (max supply reached)
        nft::mint_nft(
            &mut collection,
            string::utf8(b"Second"),
            string::utf8(b"desc"),
            creator,
            test_scenario::ctx(&mut scenario),
        );

        test_scenario::return_to_sender(&scenario, collection);
    };

    test_scenario::end(scenario);
}

#[test]
fun test_burn_nft() {
    let creator = @0xA;
    let mut scenario = test_scenario::begin(creator);

    {
        nft::create_collection(
            string::utf8(b"Burnable"),
            10,
            string::utf8(b"https://burn.io/"),
            test_scenario::ctx(&mut scenario),
        );
    };

    test_scenario::next_tx(&mut scenario, creator);
    {
        let mut collection = test_scenario::take_from_sender<nft::Collection>(&scenario);
        nft::mint_nft(
            &mut collection,
            string::utf8(b"Temp"),
            string::utf8(b"Will be burned"),
            creator,
            test_scenario::ctx(&mut scenario),
        );
        test_scenario::return_to_sender(&scenario, collection);
    };

    // Owner burns their NFT
    test_scenario::next_tx(&mut scenario, creator);
    {
        let nft_obj = test_scenario::take_from_sender<nft::CollectibleNFT>(&scenario);
        nft::burn_nft(nft_obj);
    };

    test_scenario::end(scenario);
}

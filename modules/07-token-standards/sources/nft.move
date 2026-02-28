/// Module 07 — Non-Fungible Token (NFT) with Collection
///
/// Demonstrates a capped NFT collection with sequential minting,
/// metadata, and transfer controls.
#[allow(lint(self_transfer))]
module tokens::nft;

use sui::event;
use std::string::String;

// === Error Codes ===

const E_MAX_SUPPLY_REACHED: u64 = 0;

// === Structs ===

/// The NFT itself — a unique on-chain object.
public struct CollectibleNFT has key, store {
    id: UID,
    name: String,
    description: String,
    image_url: String,
    edition: u64,
    collection_id: address,
}

/// Collection metadata and mint authority.
/// Whoever owns this object can mint new NFTs.
public struct Collection has key, store {
    id: UID,
    name: String,
    creator: address,
    max_supply: u64,
    current_supply: u64,
    base_uri: String,
}

// === Events ===

public struct NFTMinted has copy, drop {
    nft_id: address,
    edition: u64,
    recipient: address,
}

public struct CollectionCreated has copy, drop {
    collection_id: address,
    name: String,
    max_supply: u64,
}

// === Collection Management ===

/// Creates a new NFT collection with a maximum supply cap.
public fun create_collection(
    name: String,
    max_supply: u64,
    base_uri: String,
    ctx: &mut TxContext,
) {
    let collection = Collection {
        id: object::new(ctx),
        name,
        creator: tx_context::sender(ctx),
        max_supply,
        current_supply: 0,
        base_uri,
    };

    event::emit(CollectionCreated {
        collection_id: object::uid_to_address(&collection.id),
        name: collection.name,
        max_supply,
    });

    transfer::transfer(collection, tx_context::sender(ctx));
}

/// Mints a new NFT in the collection. Only the collection owner can mint.
/// Aborts if the max supply has been reached.
public fun mint_nft(
    collection: &mut Collection,
    name: String,
    description: String,
    recipient: address,
    ctx: &mut TxContext,
) {
    assert!(collection.current_supply < collection.max_supply, E_MAX_SUPPLY_REACHED);

    collection.current_supply = collection.current_supply + 1;

    let nft = CollectibleNFT {
        id: object::new(ctx),
        name,
        description,
        image_url: collection.base_uri,
        edition: collection.current_supply,
        collection_id: object::uid_to_address(&collection.id),
    };

    event::emit(NFTMinted {
        nft_id: object::uid_to_address(&nft.id),
        edition: nft.edition,
        recipient,
    });

    transfer::public_transfer(nft, recipient);
}

// === Accessors ===

public fun nft_name(nft: &CollectibleNFT): &String { &nft.name }
public fun nft_edition(nft: &CollectibleNFT): u64 { nft.edition }
public fun nft_image_url(nft: &CollectibleNFT): &String { &nft.image_url }

public fun collection_name(collection: &Collection): &String { &collection.name }
public fun collection_supply(collection: &Collection): u64 { collection.current_supply }
public fun collection_max_supply(collection: &Collection): u64 { collection.max_supply }

/// Destroys an NFT. The owner can choose to burn their NFT.
public fun burn_nft(nft: CollectibleNFT) {
    let CollectibleNFT {
        id,
        name: _,
        description: _,
        image_url: _,
        edition: _,
        collection_id: _,
    } = nft;
    object::delete(id);
}

// === Test Helpers ===

#[test_only]
public fun destroy_collection_for_testing(collection: Collection) {
    let Collection {
        id,
        name: _,
        creator: _,
        max_supply: _,
        current_supply: _,
        base_uri: _,
    } = collection;
    object::delete(id);
}

#include <boost/test/unit_test.hpp>

#include <string>
#include <vector>

#include "bignum.h"
#include "crypter.h"
#include "hash.h"
#include "key.h"
#include "ripemd160.h"
#include "uint256.h"
#include "util.h"

BOOST_AUTO_TEST_SUITE(openssl_equiv_tests)

static std::vector<unsigned char> ParseHexVch(const std::string& hex)
{
    return ParseHex(hex);
}

static std::string HexStrLower(const unsigned char* data, size_t len)
{
    return HexStr(data, data + len);
}

BOOST_AUTO_TEST_CASE(ripemd160_known_vectors)
{
    unsigned char hash[CRIPEMD160::OUTPUT_SIZE];

    RIPEMD160_Self((const unsigned char*)"", 0, hash);
    BOOST_CHECK_EQUAL(HexStrLower(hash, sizeof(hash)), "9c1185a5c5e9fc54612808977ee8f548b2258d31");

    RIPEMD160_Self((const unsigned char*)"a", 1, hash);
    BOOST_CHECK_EQUAL(HexStrLower(hash, sizeof(hash)), "0bdc9d2d256b3ee9daae347be6f4dc835a467ffe");

    RIPEMD160_Self((const unsigned char*)"abc", 3, hash);
    BOOST_CHECK_EQUAL(HexStrLower(hash, sizeof(hash)), "8eb208f7e05d987a9b044a8e98c6b087f15a0bfc");

    RIPEMD160_Self((const unsigned char*)"message digest", 14, hash);
    BOOST_CHECK_EQUAL(HexStrLower(hash, sizeof(hash)), "5d0689ef49d2fae572b881b123a85ffa21595f36");

    RIPEMD160_Self((const unsigned char*)"abcdefghijklmnopqrstuvwxyz", 26, hash);
    BOOST_CHECK_EQUAL(HexStrLower(hash, sizeof(hash)), "f71c27109c692c1b56bbdceb5b9d2865b3708dbc");
}

BOOST_AUTO_TEST_CASE(hash160_sha256_ripemd160)
{
    // Hash160("") = RIPEMD160(SHA256("")). Compare raw digest bytes;
    // uint160::GetHex reverses byte order for display.
    uint160 empty = Hash160(std::vector<unsigned char>());
    BOOST_CHECK_EQUAL(HexStr(empty.begin(), empty.end()), "b472a266d0bd89c13706a4132ccfb16f7c3b9fcb");

    const unsigned char abc[] = {'a', 'b', 'c'};
    uint160 hashAbc = Hash160(abc, abc + 3);
    BOOST_CHECK_EQUAL(HexStr(hashAbc.begin(), hashAbc.end()), "bb1be98c142444d7a56aa3981c3942a978e4dc33");
}

BOOST_AUTO_TEST_CASE(sha256_known_vector)
{
    uint256 hash = Hash((const unsigned char*)"", (const unsigned char*)"");
    // Hash() is double-SHA256. GetHex displays the digest reversed, matching
    // Bitcoin block/tx hash strings.
    BOOST_CHECK_EQUAL(hash.ToString(), "56944c5d3f98413ef45cf54545538103cc9f298e0575820ad3591376e2e0f65d");
    BOOST_CHECK_EQUAL(HexStr(hash.begin(), hash.end()), "5df6e0e2761359d30a8275058e299fcc0381534545f55cf43e41983f5d4c9456");
}

BOOST_AUTO_TEST_CASE(cbignum_setvch_getvch)
{
    // Empty / zero
    {
        CBigNum n;
        n.setvch(std::vector<unsigned char>());
        BOOST_CHECK(n.getvch().empty());
        BOOST_CHECK_EQUAL(n.GetHex(), "0");
    }

    // Single-byte positive
    {
        std::vector<unsigned char> vch = ParseHexVch("12");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK(n.getvch() == vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "12");
    }

    // Multi-byte little-endian value 0x1234 -> bytes 34 12
    {
        std::vector<unsigned char> vch = ParseHexVch("3412");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK(n.getvch() == vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "1234");
    }

    // MPI treats the high bit of the most-significant byte as a sign bit.
    // A lone 0x80 is negative zero: OpenSSL 1.0.2 and 3.x both collapse it
    // to zero, matching Bitcoin 0.8 CBigNum. Script CastToBool still treats
    // a raw stack item of 0x80 as false without going through a non-zero
    // bignum.
    {
        std::vector<unsigned char> vch = ParseHexVch("80");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "0");
        BOOST_CHECK(n.getvch().empty());
    }

    {
        std::vector<unsigned char> vch = ParseHexVch("0080");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "0");
        BOOST_CHECK(n.getvch().empty());
    }

    // Explicit negative: 0x81 = -1
    {
        std::vector<unsigned char> vch = ParseHexVch("81");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "-1");
        BOOST_CHECK(n.getvch() == vch);
    }

    // Multi-byte with sign byte
    {
        std::vector<unsigned char> vch = ParseHexVch("ffff00");
        CBigNum n;
        n.setvch(vch);
        BOOST_CHECK(n.getvch() == vch);
        BOOST_CHECK_EQUAL(n.GetHex(), "ffff");
    }
}

BOOST_AUTO_TEST_CASE(cbignum_uint256_roundtrip)
{
    uint256 zero = 0;
    BOOST_CHECK(CBigNum(zero).getuint256() == zero);

    uint256 one = 1;
    BOOST_CHECK(CBigNum(one).getuint256() == one);

    uint256 max = ~uint256(0);
    BOOST_CHECK(CBigNum(max).getuint256() == max);

    uint256 highbit = uint256(1) << 255;
    BOOST_CHECK(CBigNum(highbit).getuint256() == highbit);

    uint256 mid;
    mid.SetHex("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef");
    BOOST_CHECK(CBigNum(mid).getuint256() == mid);
}

BOOST_AUTO_TEST_CASE(cbignum_compact_trinity_difficulty)
{
    // Mainnet Trinity PoW limit is (~uint256(0) >> 20). Compact encoding
    // keeps a 23-bit mantissa, so SetCompact(GetCompact(x)) is not always
    // bit-identical to x; GetCompact of the decoded target must be stable.
    CBigNum bnLimit(~uint256(0) >> 20);
    unsigned int nLimit = bnLimit.GetCompact();
    CBigNum decoded;
    decoded.SetCompact(nLimit);
    BOOST_CHECK_EQUAL(decoded.GetCompact(), nLimit);
    BOOST_CHECK(decoded.getuint256() <= bnLimit.getuint256());

    // Regtest compact 0x207fffff is the canonical encoding of ~uint256(0)>>1
    // after the compact mantissa truncation.
    CBigNum bnReg(~uint256(0) >> 1);
    BOOST_CHECK_EQUAL(bnReg.GetCompact(), 0x207fffffu);
    CBigNum decodedReg;
    decodedReg.SetCompact(0x207fffff);
    BOOST_CHECK_EQUAL(decodedReg.GetCompact(), 0x207fffffu);

    // Genesis-style compact values used by Trinity headers.
    const unsigned int bits[] = {
        0x1d00ffff, 0x1b0404cb, 0x1a05db8b, 0x1c0fffff, 0x207fffff, nLimit
    };
    for (unsigned int i = 0; i < ARRAYLEN(bits); i++)
    {
        CBigNum n;
        n.SetCompact(bits[i]);
        unsigned int again = n.GetCompact();
        CBigNum n2;
        n2.SetCompact(again);
        BOOST_CHECK(n.getuint256() == n2.getuint256());
    }
}

BOOST_AUTO_TEST_CASE(cbignum_arithmetic_shifts)
{
    CBigNum a = 100;
    CBigNum b = 7;
    BOOST_CHECK_EQUAL((a + b).GetHex(), "6b");
    BOOST_CHECK_EQUAL((a - b).GetHex(), "5d");
    BOOST_CHECK_EQUAL((a * b).GetHex(), "2bc");
    BOOST_CHECK_EQUAL((a / b).GetHex(), "e");
    BOOST_CHECK_EQUAL((a % b).GetHex(), "2");

    CBigNum s = 1;
    s <<= 255;
    BOOST_CHECK_EQUAL(s.GetHex(), "8000000000000000000000000000000000000000000000000000000000000000");
    s >>= 255;
    BOOST_CHECK_EQUAL(s.GetHex(), "1");

    CBigNum n = 5;
    BOOST_CHECK(n > 4);
    BOOST_CHECK(n >= 5);
    BOOST_CHECK(n < 6);
    BOOST_CHECK(n <= 5);
    BOOST_CHECK(n == 5);
    BOOST_CHECK(n != 4);

    CBigNum neg = -5;
    BOOST_CHECK_EQUAL(neg.GetHex(), "-5");
    BOOST_CHECK(neg < 0);

    CBigNum inc = 1;
    BOOST_CHECK_EQUAL((++inc).GetHex(), "2");
    BOOST_CHECK_EQUAL((inc++).GetHex(), "2");
    BOOST_CHECK_EQUAL(inc.GetHex(), "3");
    BOOST_CHECK_EQUAL((--inc).GetHex(), "2");
}

BOOST_AUTO_TEST_CASE(ecdsa_sign_verify_roundtrip)
{
    CKey key;
    key.MakeNewKey(true);
    CPubKey pubkey = key.GetPubKey();
    BOOST_CHECK(pubkey.IsValid());
    BOOST_CHECK(pubkey.IsCompressed());

    uint256 hash;
    hash.SetHex("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef");

    std::vector<unsigned char> vchSig;
    BOOST_CHECK(key.Sign(hash, vchSig));
    BOOST_CHECK(pubkey.Verify(hash, vchSig));

    uint256 other = hash;
    other ^= uint256(1);
    BOOST_CHECK(!pubkey.Verify(other, vchSig));

    std::vector<unsigned char> vchCompact;
    BOOST_CHECK(key.SignCompact(hash, vchCompact));
    BOOST_CHECK_EQUAL(vchCompact.size(), 65u);
    BOOST_CHECK(pubkey.VerifyCompact(hash, vchCompact));

    CPubKey recovered;
    BOOST_CHECK(recovered.RecoverCompact(hash, vchCompact));
    BOOST_CHECK(recovered == pubkey);

    CPrivKey priv = key.GetPrivKey();
    CKey loaded;
    BOOST_CHECK(loaded.SetPrivKey(priv, true));
    BOOST_CHECK(loaded.GetPubKey() == pubkey);
}

BOOST_AUTO_TEST_CASE(ccrypter_aes256cbc_roundtrip)
{
    CCrypter crypt;
    CKeyingMaterial key(WALLET_CRYPTO_KEY_SIZE);
    std::vector<unsigned char> iv(WALLET_CRYPTO_KEY_SIZE);
    for (unsigned int i = 0; i < WALLET_CRYPTO_KEY_SIZE; i++)
    {
        key[i] = (unsigned char)(0xa0 + i);
        iv[i] = (unsigned char)(0x10 + i);
    }
    BOOST_CHECK(crypt.SetKey(key, iv));

    CKeyingMaterial plaintext(32);
    for (unsigned int i = 0; i < plaintext.size(); i++)
        plaintext[i] = (unsigned char)i;

    std::vector<unsigned char> ciphertext;
    BOOST_CHECK(crypt.Encrypt(plaintext, ciphertext));
    BOOST_CHECK(ciphertext.size() > plaintext.size());

    // AES-256-CBC with a fixed key/IV is deterministic.
    std::vector<unsigned char> ciphertext2;
    BOOST_CHECK(crypt.Encrypt(plaintext, ciphertext2));
    BOOST_CHECK(ciphertext == ciphertext2);

    CKeyingMaterial decrypted;
    BOOST_CHECK(crypt.Decrypt(ciphertext, decrypted));
    BOOST_CHECK(decrypted == plaintext);

    // Passphrase derivation (EVP_BytesToKey + SHA-512) must round-trip.
    CCrypter pass;
    SecureString strPass = "trinity-wallet-passphrase";
    std::vector<unsigned char> salt(WALLET_CRYPTO_SALT_SIZE, 0x42);
    BOOST_CHECK(pass.SetKeyFromPassphrase(strPass, salt, 25000, 0));
    std::vector<unsigned char> cryptedPass;
    BOOST_CHECK(pass.Encrypt(plaintext, cryptedPass));
    CKeyingMaterial decryptedPass;
    BOOST_CHECK(pass.Decrypt(cryptedPass, decryptedPass));
    BOOST_CHECK(decryptedPass == plaintext);

    // EncryptSecret / DecryptSecret is the wallet.dat private-key path.
    uint256 ivHash;
    ivHash.SetHex("1111111111111111111111111111111111111111111111111111111111111111");
    std::vector<unsigned char> secretCipher;
    BOOST_CHECK(EncryptSecret(key, plaintext, ivHash, secretCipher));
    CKeyingMaterial secretPlain;
    BOOST_CHECK(DecryptSecret(key, secretCipher, ivHash, secretPlain));
    BOOST_CHECK(secretPlain == plaintext);
}

BOOST_AUTO_TEST_SUITE_END()

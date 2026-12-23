#include <boost/test/unit_test.hpp>

#include "main.h"
#include "core.h"

BOOST_AUTO_TEST_SUITE(mining_algo_tests)

BOOST_AUTO_TEST_CASE(runtime_mining_algorithm_switch)
{
    int nOriginal = GetMiningAlgo();

    BOOST_CHECK(SetMiningAlgo(ALGO_SHA256D));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), ALGO_SHA256D);

    BOOST_CHECK(SetMiningAlgo(ALGO_SCRYPT));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), ALGO_SCRYPT);

    BOOST_CHECK(SetMiningAlgo(ALGO_GROESTL));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), ALGO_GROESTL);

    BOOST_CHECK(!SetMiningAlgo(-1));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), ALGO_GROESTL);
    BOOST_CHECK(!SetMiningAlgo(NUM_ALGOS));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), ALGO_GROESTL);

    BOOST_CHECK(SetMiningAlgo(nOriginal));
    BOOST_CHECK_EQUAL(GetMiningAlgo(), nOriginal);
}

BOOST_AUTO_TEST_CASE(coinbase_maturity_constant)
{
    BOOST_CHECK_EQUAL(COINBASE_MATURITY, 100);
}

BOOST_AUTO_TEST_SUITE_END()

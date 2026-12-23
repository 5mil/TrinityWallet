#include <boost/test/unit_test.hpp>

#include "fees.h"
#include "main.h"
#include "coincontrol.h"

using namespace std;

BOOST_AUTO_TEST_SUITE(fees_tests)

BOOST_AUTO_TEST_CASE(block_time_uses_one_minute_spacing)
{
    BOOST_CHECK_EQUAL(TARGET_BLOCK_SPACING, 60);
    BOOST_CHECK_EQUAL(TARGET_BLOCK_SPACING_SECONDS, 60);
    BOOST_CHECK_EQUAL(BlocksToMinutes(1), 1.0);
    BOOST_CHECK_EQUAL(BlocksToMinutes(6), 6.0);
    BOOST_CHECK_EQUAL(BlocksToMinutes(12), 12.0);
}

BOOST_AUTO_TEST_CASE(fee_estimator_falls_back_without_history)
{
    CBlockPolicyEstimator estimator(1000);
    BOOST_CHECK_EQUAL(estimator.GetHistoryCount(), 0u);
    BOOST_CHECK_EQUAL(estimator.EstimateFee(1), estimator.GetDefaultFeeRate());
    BOOST_CHECK_EQUAL(estimator.EstimateFee(6), estimator.GetDefaultFeeRate());
}

BOOST_AUTO_TEST_CASE(fee_estimator_records_observed_rates)
{
    CBlockPolicyEstimator estimator(1000);

    vector<int64> block1;
    block1.push_back(10000);
    block1.push_back(20000);
    block1.push_back(30000);
    estimator.RecordBlockFeeRates(100, block1);

    vector<int64> block2;
    block2.push_back(12000);
    block2.push_back(22000);
    estimator.RecordBlockFeeRates(101, block2);

    // Fewer than 3 blocks still uses the default
    BOOST_CHECK_EQUAL(estimator.GetHistoryCount(), 2u);
    BOOST_CHECK_EQUAL(estimator.EstimateFee(6), estimator.GetDefaultFeeRate());

    vector<int64> block3;
    block3.push_back(18000);
    block3.push_back(20000);
    block3.push_back(24000);
    estimator.RecordBlockFeeRates(102, block3);

    BOOST_CHECK_EQUAL(estimator.GetHistoryCount(), 3u);

    int64 nStandard = estimator.EstimateFee(6);
    int64 nNext = estimator.EstimateFee(1);
    int64 nEconomy = estimator.EstimateFee(12);

    BOOST_CHECK(nStandard >= estimator.GetMinFeeRate());
    BOOST_CHECK(nNext >= nStandard);
    BOOST_CHECK(nEconomy <= nStandard);
    BOOST_CHECK(nStandard != estimator.GetDefaultFeeRate() || nNext != estimator.GetDefaultFeeRate());
}

BOOST_AUTO_TEST_CASE(fee_estimator_trims_old_history)
{
    CBlockPolicyEstimator estimator(1000);
    for (int i = 0; i < 30; i++)
    {
        vector<int64> rates;
        rates.push_back(15000 + i);
        estimator.RecordBlockFeeRates(i + 1, rates);
    }
    BOOST_CHECK(estimator.GetHistoryCount() <= 25u);
    BOOST_CHECK(estimator.GetHistoryCount() >= 3u);
}

BOOST_AUTO_TEST_CASE(coin_control_fee_fields)
{
    CCoinControl coinControl;
    BOOST_CHECK(!coinControl.fUseCustomFee);
    BOOST_CHECK(!coinControl.fUseConfirmTarget);

    coinControl.SetConfirmTarget(3);
    BOOST_CHECK(coinControl.fUseConfirmTarget);
    BOOST_CHECK_EQUAL(coinControl.nConfirmTarget, 3);

    coinControl.SetCustomFeeRate(25000);
    BOOST_CHECK(coinControl.fUseCustomFee);
    BOOST_CHECK_EQUAL(coinControl.nCustomFeeRate, 25000);

    coinControl.UseEstimatedFee();
    BOOST_CHECK(!coinControl.fUseCustomFee);

    coinControl.ClearConfirmTarget();
    BOOST_CHECK(!coinControl.fUseConfirmTarget);
}

BOOST_AUTO_TEST_SUITE_END()

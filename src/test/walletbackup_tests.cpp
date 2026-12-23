#include <boost/test/unit_test.hpp>
#include <boost/filesystem.hpp>
#include <boost/filesystem/fstream.hpp>

#include "util.h"
#include "wallet.h"
#include "walletdb.h"
#include "version.h"

using namespace std;

BOOST_AUTO_TEST_SUITE(walletbackup_tests)

BOOST_AUTO_TEST_CASE(fresh_wallet_skips_backup)
{
    boost::filesystem::path pathMissing = GetDataDir() / "no-such-wallet.dat";
    if (boost::filesystem::exists(pathMissing))
        boost::filesystem::remove(pathMissing);

    BOOST_CHECK(BackupWalletIfClientUpgraded("no-such-wallet.dat"));
    BOOST_CHECK(!boost::filesystem::exists(GetDataDir() / "backups" / "no-such-wallet.dat"));
}

BOOST_AUTO_TEST_CASE(pre_upgrade_wallet_backup)
{
    namespace fs = boost::filesystem;

    string strWallet = "backup_test_wallet.dat";
    fs::path pathWallet = GetDataDir() / strWallet;
    fs::path pathBackups = GetDataDir() / "backups";
    fs::path pathVersion = pathBackups / "last_client_version";

    if (fs::exists(pathVersion))
        fs::remove(pathVersion);

    {
        fs::ofstream fileWallet(pathWallet);
        fileWallet << "trinity-wallet-backup-test";
    }
    BOOST_CHECK(fs::exists(pathWallet));

    BOOST_CHECK(BackupWalletIfClientUpgraded(strWallet));
    BOOST_CHECK(fs::exists(pathBackups));
    BOOST_CHECK(fs::is_directory(pathBackups));
    BOOST_CHECK(fs::exists(pathVersion));

    int nBackups = 0;
    fs::directory_iterator end;
    for (fs::directory_iterator it(pathBackups); it != end; ++it)
    {
        if (fs::is_regular_file(it->path()) && it->path().filename().string().find("wallet-") == 0)
            nBackups++;
    }
    BOOST_CHECK(nBackups >= 1);

    // Original wallet is left in place and unchanged in format
    BOOST_CHECK(fs::exists(pathWallet));

    // A second call with the recorded client version should not fail
    BOOST_CHECK(BackupWalletIfClientUpgraded(strWallet));
}

BOOST_AUTO_TEST_SUITE_END()

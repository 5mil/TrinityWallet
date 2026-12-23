#include <QTest>
#include <QObject>

#include "uritests.h"

// This is all you need to run all the tests
int main(int argc, char *argv[])
{
    bool fInvalid = false;

    URITests test1;
    // Pass argv so Qt Test honors -o and writes the result file.
    if (QTest::qExec(&test1, argc, argv) != 0)
        fInvalid = true;

    return fInvalid;
}

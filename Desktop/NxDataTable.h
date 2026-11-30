#pragma once
#include "QTableView"
#include "XStandardItemModel.h"

// Header dọc (setVerticalHeaderFormat, setVerticalHeaderProvider) và setText(index, text)
// có sẵn từ XStandardItemModel của xqt.
class NxDataTable : public XStandardItemModel
{
public:
    NxDataTable();
    NxDataTable( int rows, int cols );
    ~NxDataTable();


public:
    static NxDataTable* FromTableView( QTableView* table, QStringList headers );
};


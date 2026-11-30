#include "NxDataTable.h"

NxDataTable::NxDataTable() : XStandardItemModel( nullptr )
{

}

NxDataTable::NxDataTable( int rows, int cols ) : XStandardItemModel( rows, cols, nullptr )
{

}

NxDataTable::~NxDataTable()
{

}


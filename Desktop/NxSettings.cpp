#include "NxSettings.h"
#include "QCoreApplication"
#include "QDir"
#include "QFile"
#include "QFileInfo"
#include "QJsonDocument"
#include "QJsonArray"
#include "QJsonObject"

#include "NxFileManager.h"
#include "NxDatabase.h"
#include "NxEvent.h"

namespace
{
    const QString appRegPath = QString( "HKEY_CURRENT_USER\\Software\\Laser Marking System" );
}

HxRegistrySetting::HxRegistrySetting() :
    QSettings( appRegPath, QSettings::NativeFormat ),
    m_regPath( appRegPath )
{
    m_defaultValues[ DatabaseFilePath ] = value( DatabaseFilePath, "D:/LMS/LMS.db" );
    m_defaultValues[ DataRootDir ] = value( DataRootDir, qApp->applicationDirPath() + "/data" );
    m_defaultValues[ IVProgramDir ] = value( IVProgramDir, qApp->applicationDirPath() + "/data/IV-PROGRAMS" );
    m_defaultValues[ ThemeRootDir ] = value( ThemeRootDir, qApp->applicationDirPath() + "/themes" );
    m_defaultValues[ ThemeSetting ] = value( ThemeSetting, "Default" );
    m_defaultValues[ AdminPassword ] = value( AdminPassword, "Laser" );
    m_defaultValues[ SuperPassword ] = value( SuperPassword, "Super123" );
    m_defaultValues[ LeaderPassword ] = value( LeaderPassword, "Leader123" );
    m_defaultValues[ LaserConnPort ] = value( LaserConnPort, "COM1" );
    m_defaultValues[ PLCConnIPAddress ] = value( PLCConnIPAddress, "192.168.0.11" );
    m_defaultValues[ PLCConnPort ] = value( PLCConnPort, 8501 );
    m_defaultValues[ RegCvWidth ] = value( RegCvWidth, "DM230" );
    m_defaultValues[ RegStopper ] = value( RegStopper, "MR30103" );
    m_defaultValues[ RegPassMode ] = value( RegPassMode, "MR30107" );
    m_defaultValues[ RegSoftwareReady ] = value( RegSoftwareReady, "MR30100" );
    m_defaultValues[ RegLaserTrigger ] = value( RegLaserTrigger, "MR30000" );
    m_defaultValues[ RegLaserTriggerConfirm ] = value( RegLaserTriggerConfirm, "MR30110" );
    m_defaultValues[ RegLaserStop ] = value( RegLaserStop, "MR30001" );
    m_defaultValues[ RegLaserStopConfirm ] = value( RegLaserStopConfirm, "MR30111" );
    m_defaultValues[ RegBarcodeHasData ] = value( RegBarcodeHasData, "MR30002" );
    m_defaultValues[ RegBarcodeConfirm ] = value( RegBarcodeConfirm, "MR30111" );
    m_defaultValues[ RegBarcodeData ] = value( RegBarcodeData, "DM350" );
    m_defaultValues[ RegBarcodeOK ] = value( RegBarcodeOK, "MR30105" );
    m_defaultValues[ RegBarcodeNG ] = value( RegBarcodeNG, "MR30106" );
    m_defaultValues[ RegMarkingResult ] = value( RegMarkingResult, "MR30101" );
}

// QSettings cannot be copied: only the cached values are. The registry path and the default
// values are the same for every instance.
HxRegistrySetting& HxRegistrySetting::operator = ( const HxRegistrySetting& other )
{
    m_dataLoaded = other.m_dataLoaded;
    m_dataToSave = other.m_dataToSave;
    return *this;
}

// The loaded value of key, else the registry value (then kept as loaded), else its default value,
// else an invalid QVariant (false, 0, 0.0 or a null QString once converted).
QVariant HxRegistrySetting::Value( QAnyStringView key )
{
    const QString name = key.toString();

    auto loaded = m_dataLoaded.find( name );
    if ( loaded != m_dataLoaded.end() )
        return loaded->second;

    if ( contains( key ) )
        return m_dataLoaded[ name ] = value( key );

    auto defaultValue = m_defaultValues.find( name );
    if ( defaultValue != m_defaultValues.end() )
        return defaultValue->second;

    return QVariant();
}

bool HxRegistrySetting::Bool( QAnyStringView key )
{
    return Value( key ).toBool();
}

int HxRegistrySetting::Int( QAnyStringView key )
{
    return Value( key ).toInt();
}

double HxRegistrySetting::Double( QAnyStringView key )
{
    return Value( key ).toDouble();
}

QString HxRegistrySetting::String( QAnyStringView key )
{
    return Value( key ).toString();
}

void HxRegistrySetting::Set( QAnyStringView key, const QVariant& value )
{
    m_dataToSave[ key.toString() ] = value;
}

void HxRegistrySetting::Clear()
{
    m_dataLoaded.clear();
    m_dataToSave.clear();
}

void HxRegistrySetting::Load()
{
    m_dataLoaded.clear();
    auto keys = allKeys();
    for ( auto& key : keys )
    {
        m_dataLoaded[ key ] = value( key );
    }
}

void HxRegistrySetting::Save()
{
    for ( auto &[key, value] : m_dataToSave )
    {
        setValue( key, value );
    }
}


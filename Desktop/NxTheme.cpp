#include "NxTheme.h"

#include "QCoreApplication"
#include "QSettings"
#include "QDir"
#include "QGraphicsDropShadowEffect"
#include "QToolTip"
#include "QJsonDocument"
#include "QJsonObject"
#include "QJsonArray"
#include "QRegularExpression"
#include "QStyle"

#include "NxFileManager.h"
#include "NxSettings.h"
#include "NxEvent.h"

namespace
{
    // Tìm file trong thư mục, không phân biệt hoa thường (Linux phân biệt: Color.json khác color.json).
    QString FindFileNoCase( const QString& dir, const QString& name )
    {
        const QFileInfoList files = QDir( dir ).entryInfoList( QDir::Files );
        for ( auto& file : files )
        {
            if ( file.fileName().compare( name, Qt::CaseInsensitive ) == 0 )
                return file.absoluteFilePath();
        }
        return dir + "/" + name;
    }

    // Màu dạng "#RRGGBB", "#AARRGGBB", tên SVG, "rgb(r, g, b)" hoặc "rgba(r, g, b, a)" (a: 0-255).
    QColor ParseColor( const QString& text )
    {
        static const QRegularExpression rgb(
            QStringLiteral( "^\\s*rgba?\\(\\s*(\\d+)\\s*,\\s*(\\d+)\\s*,\\s*(\\d+)\\s*(?:,\\s*(\\d+)\\s*)?\\)\\s*$" ) );
        const QRegularExpressionMatch match = rgb.match( text );
        if ( match.hasMatch() )
        {
            const int alpha = match.captured( 4 ).isEmpty() ? 255 : match.captured( 4 ).toInt();
            return QColor( match.captured( 1 ).toInt(), match.captured( 2 ).toInt(), match.captured( 3 ).toInt(), alpha );
        }
        return QColor::fromString( text.trimmed() );
    }
}

void MakeTransparentWindow( QWidget* pWidget )
{
    if ( !pWidget )
        return;
    pWidget->setAttribute( Qt::WA_TranslucentBackground );
    auto flags = pWidget->windowFlags();
    flags |= Qt::FramelessWindowHint;
    pWidget->setWindowFlags( flags );
}

void MakeShadow( QWidget* pWidget, QPoint offset, double radius, QColor color )
{
    QGraphicsDropShadowEffect* shadowEffect = new QGraphicsDropShadowEffect();
    shadowEffect->setOffset( offset );  // Đặt độ dịch chuyển bóng
    shadowEffect->setBlurRadius( radius ); // Đặt bán kính làm mờ
    shadowEffect->setColor( color ); // Đặt màu bóng
    pWidget->setGraphicsEffect( shadowEffect );
}

NxTheme::NxTheme()
{
}

NxTheme::~NxTheme()
{
    if ( m_pThemeWatcher )
    {
        delete m_pThemeWatcher;
        m_pThemeWatcher = nullptr;
    }
}

QStringList NxTheme::GetThemes()
{
    Reset();
    std::map<QString, QString> itemsMap
    {
        {"default","Default"}
    };

    auto settings = HxRegistrySetting();
    QString rootDir = settings.String( ThemeRootDir );
    QFileInfoList dirs = QDir( rootDir ).entryInfoList( QDir::Dirs | QDir::NoDotAndDotDot );
    for ( auto& it : dirs )
    {
        QString name = it.fileName();
        QString key = name.toLower();
        auto itFind = itemsMap.find( key );
        if ( itFind != itemsMap.end() )
            itemsMap[ key ] = name;
    }

    QStringList items;
    for ( auto& [key, name] : itemsMap )
        items.push_back( name );
    return items;
}

QString NxTheme::GetStyleSheets( const QStringList& names )
{
    Reset();
    QStringList items;
    if ( names.isEmpty() )
    {
        for ( auto& [name, css] : m_styleSheets )
            items.push_back( css );
    }
    else
    {
        for ( auto& name : names )
        {
            items.push_back( m_styleSheets[ name ] );
        }
    }
    return items.join( "\n" );
}

QColor NxTheme::GetColor( const QString& profile )
{
    QString textColor = m_colorMap[ profile ];
    return QColor( textColor );
}

void NxTheme::SetTheme( const QString& name )
{
    Reset();
    auto settings = HxRegistrySetting();
    settings.Set( ThemeSetting, name );
    settings.Save();
    Refresh();
}

void NxTheme::Refresh()
{
    Reset();
    auto settings = HxRegistrySetting();
    QString rootDir = settings.String( ThemeRootDir );
    QString current = settings.String( ThemeSetting );
    QString themeDir = rootDir + "/" + current;

    if ( !QDir( themeDir ).exists() )
        return;

    disconnect( m_pThemeWatcher, &QFileSystemWatcher::directoryChanged, this, &NxTheme::OnThemeChanged );
    disconnect( m_pThemeWatcher, &QFileSystemWatcher::fileChanged, this, &NxTheme::OnThemeChanged );
    m_themeDir = themeDir;
    QStringList currentDirs = m_pThemeWatcher->files();
    if ( !currentDirs.empty() )
        m_pThemeWatcher->removePaths( currentDirs );

    QStringList items = GetFilesAndFolders( m_themeDir );
    m_pThemeWatcher->addPaths( items );
    OnThemeChanged( m_themeDir );
    connect( m_pThemeWatcher, &QFileSystemWatcher::directoryChanged, this, &NxTheme::OnThemeChanged );
    connect( m_pThemeWatcher, &QFileSystemWatcher::fileChanged, this, &NxTheme::OnThemeChanged );

}

void NxTheme::Reset()
{
    if ( !m_pThemeWatcher )
        m_pThemeWatcher = new QFileSystemWatcher();
    auto settings = HxRegistrySetting();
    QString rootDir = settings.String( ThemeRootDir );
    if ( rootDir.isEmpty() || !QDir( rootDir ).exists() )
    {
        rootDir = qApp->applicationDirPath() + "/Themes";
        settings.Set( ThemeRootDir, rootDir );
        settings.Save();
    }

    QString current = settings.String( ThemeSetting );
    if ( current.isEmpty() )
    {
        settings.Set( ThemeSetting, "Default" );
        settings.Save();
    }
}

void NxTheme::LoadStyleSheets()
{
    QFileInfoList fileLists = QDir( m_themeDir + "/css" ).entryInfoList( QDir::Files | QDir::NoDotAndDotDot );
    QString imageDir = QString( "%1/images" ).arg( m_themeDir );

    for ( auto& fileInfo : fileLists )
    {
        QString extend = fileInfo.suffix().toLower();
        if ( extend != "css" )
            continue;

        QString baseName = fileInfo.baseName().toLower();
        QFile file( fileInfo.absoluteFilePath() );
        if ( !file.open( QIODevice::ReadOnly ) )
            continue;

        QString css = file.readAll();
        file.close();
        if ( css.isEmpty() )
            continue;

        m_styleSheets[ baseName ] = css.replace( "#image-dir", imageDir );
    }
}

void NxTheme::LoadColors()
{
    QString fileName = FindFileNoCase( m_themeDir + "/data", "color.json" );
    QFile file( fileName );

    if ( !file.open( QIODevice::ReadOnly ) )
        return;

    QByteArray json = file.readAll();
    file.close();

    QJsonDocument doc = QJsonDocument::fromJson( json );
    QJsonObject obj = doc.object();
    for ( auto& key : obj.keys() )
    {
        m_colorMap[ key ] = obj.value( key ).toString();
    }
}

void NxTheme::LoadPalette()
{
    const std::map<QString, QPalette::ColorGroup> colorGroup = {
        {"Active",QPalette::Active},
        {"Disabled",QPalette::Disabled},
        {"Inactive",QPalette::Inactive},
        {"NColorGroups",QPalette::NColorGroups},
        {"Current",QPalette::Current},
        {"All",QPalette::All},
        {"Normal",QPalette::Normal}
    };

    const std::map<QString, QPalette::ColorRole> colorRoles = {
        {"WindowText",QPalette::WindowText},
        {"Button",QPalette::Button},
        {"Light",QPalette::Light},
        {"Midlight",QPalette::Midlight},
        {"Dark",QPalette::Dark},
        {"Mid",QPalette::Mid},
        {"Text",QPalette::Text},
        {"BrightText",QPalette::BrightText},
        {"ButtonText",QPalette::ButtonText},
        {"Base",QPalette::Base},
        {"Shadow",QPalette::Shadow},
        {"Highlight",QPalette::Highlight},
        {"HighlightedText",QPalette::HighlightedText},
        {"Link",QPalette::Link},
        {"LinkVisited",QPalette::LinkVisited},
        {"AlternateBase",QPalette::AlternateBase},
        {"NoRole",QPalette::NoRole},
        {"ToolTipBase",QPalette::ToolTipBase},
        {"ToolTipText",QPalette::ToolTipText},
        {"PlaceholderText",QPalette::PlaceholderText},
        {"Accent",QPalette::Accent},
        {"NColorRoles",QPalette::NColorRoles}
    };

    // data/Palettes.json: { "Palettes": [ { "Group": "All", "Role": "Window", "Color": "#F3F6FB" }, ... ] }
    QFile file( FindFileNoCase( m_themeDir + "/data", "Palettes.json" ) );
    if ( !file.open( QIODevice::ReadOnly ) )
        return;
    const QJsonArray items = QJsonDocument::fromJson( file.readAll() ).object().value( "Palettes" ).toArray();
    file.close();
    if ( items.isEmpty() )
        return;

    // Bắt đầu từ bảng màu chuẩn của style, rồi ghi đè các màu trong file.
    // Nhóm "All" áp trước, các nhóm riêng (Disabled, Inactive...) áp sau để ghi đè lên.
    QPalette palette = qApp->style()->standardPalette();
    for ( bool allGroup : { true, false } )
    {
        for ( const auto& value : items )
        {
            const QJsonObject item = value.toObject();
            auto group = colorGroup.find( item.value( "Group" ).toString() );
            auto role = colorRoles.find( item.value( "Role" ).toString() );
            if ( group == colorGroup.end() || role == colorRoles.end() )
                continue;
            if ( ( group->second == QPalette::All ) != allGroup )
                continue;
            const QColor color = ParseColor( item.value( "Color" ).toString() );
            if ( color.isValid() )
                palette.setColor( group->second, role->second, color );
        }
    }
    qApp->setPalette( palette );
}

void NxTheme::OnThemeChanged( const QString& )
{
    LoadStyleSheets();
    LoadColors();
    LoadPalette();
    qApp->setStyleSheet( GetStyleSheets() );
}

bool NxTheme::eventFilter( QObject* watched, QEvent* event )
{
    NxEvent* NxEvent( nullptr );
    NxEvent::Type type;
    if ( !NxEvent::IsCustomEvent( event, NxEvent, type ) )
        return QObject::eventFilter( watched, event );

    switch ( type )
    {
    case NxEvent::eSettingChanged:
        m_settings.Load();
        break;
    default:
        break;
    }
    return QObject::eventFilter( watched, event );
}

NxTheme* Theme()
{
    static NxTheme instance;
    return &instance;
}

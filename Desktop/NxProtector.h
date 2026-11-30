#pragma once
#include "QObject"
#include "QString"
#include "NxProfile.h"

class NxProtector : public QObject
{
    Q_OBJECT
public:
    explicit NxProtector();
    ~NxProtector();
    bool Login( QString name, QString pass );
    // Chỉ phục vụ debug: có file debug.txt cạnh file chạy thì đăng nhập Admin, không cần mật khẩu.
    // Trả về true nếu đã đăng nhập theo cách này.
    bool LoginForDebug();
    void Logout();
    NxProfilePtr Profile();
private:
    void SetLoggedIn( const QString& name, const QString& pass );

    HxRegistrySetting m_settings;
    NxProfilePtr m_pProfile;
    bool eventFilter( QObject* watched, QEvent* event );
};


NxProtector* Protector();

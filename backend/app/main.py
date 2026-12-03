
import socket
import threading

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from zeroconf import IPVersion, ServiceInfo, Zeroconf

from app.database.connection import get_connection
from app.routes.auth import router as auth_router, ensure_default_admin
from app.routes.profile import router as profile_router
from app.routes.predict import router as predict_router


# ============================================================
# CREATE FASTAPI APP
# ============================================================

app = FastAPI(
    title="Cognitrix API",
    description="Cognitrix Authentication and Fruit Prediction API",
    version="1.0.0",
)


# ============================================================
# mDNS SERVICE DISCOVERY
# ============================================================

MDNS_SERVICE_TYPE = "_freshgrade._tcp.local."
MDNS_SERVICE_NAME = "Fresh Grade AI._freshgrade._tcp.local."
BACKEND_PORT = 8000

zeroconf_instance = None
service_info = None

mdns_lock = threading.Lock()
mdns_thread = None


def get_lan_ip():
    """Find the preferred local IPv4 address."""
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)

    try:
        # Selects the network interface without sending app data.
        sock.connect(("8.8.8.8", 80))
        ip_address = sock.getsockname()[0]

        if ip_address.startswith("127."):
            raise RuntimeError("A LAN IPv4 address was not found.")

        return ip_address

    finally:
        sock.close()


def register_mdns_service():
    """Advertise the API using mDNS."""
    global zeroconf_instance, service_info

    with mdns_lock:
        if zeroconf_instance is not None:
            return

        local_zeroconf = None

        try:
            ip_address = get_lan_ip()

            info = ServiceInfo(
                type_=MDNS_SERVICE_TYPE,
                name=MDNS_SERVICE_NAME,
                addresses=[socket.inet_aton(ip_address)],
                port=BACKEND_PORT,
                properties={
                    "service": "Fresh Grade AI",
                    "path": "/health",
                },
                server="fresh-grade-ai.local.",
            )

            local_zeroconf = Zeroconf(
                ip_version=IPVersion.V4Only,
            )

            local_zeroconf.register_service(
                info,
                allow_name_change=True,
            )

            zeroconf_instance = local_zeroconf
            service_info = info

            print(
                f"mDNS discovery enabled: "
                f"http://{ip_address}:{BACKEND_PORT}"
            )
            print(f"mDNS service: {MDNS_SERVICE_TYPE}")

        except Exception as exc:
            print(
                "mDNS registration failed:",
                type(exc).__name__,
                str(exc),
            )

            if local_zeroconf is not None:
                try:
                    local_zeroconf.close()
                except Exception:
                    pass

            zeroconf_instance = None
            service_info = None


def register_mdns_service_in_background():
    """Run mDNS registration outside the FastAPI event loop."""
    global mdns_thread

    if mdns_thread is not None and mdns_thread.is_alive():
        return

    mdns_thread = threading.Thread(
        target=register_mdns_service,
        name="fresh-grade-mdns",
        daemon=True,
    )
    mdns_thread.start()


def unregister_mdns_service():
    """Unregister mDNS and close its resources."""
    global zeroconf_instance, service_info

    with mdns_lock:
        current_zeroconf = zeroconf_instance
        current_service = service_info

        zeroconf_instance = None
        service_info = None

        if current_zeroconf is None:
            return

        try:
            if current_service is not None:
                current_zeroconf.unregister_service(current_service)

            current_zeroconf.close()
            print("mDNS service stopped.")

        except Exception as exc:
            print(
                "mDNS shutdown warning:",
                type(exc).__name__,
                str(exc),
            )


# ============================================================
# CORS CONFIGURATION
# ============================================================

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Development only
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ============================================================
# REGISTER ROUTERS
# ============================================================

app.include_router(
    auth_router,
    prefix="/auth",
    tags=["Authentication"],
)

app.include_router(
    profile_router,
    prefix="/profile",
    tags=["Profile"],
)

app.include_router(
    predict_router,
    prefix="/predict",
    tags=["Prediction"],
)


# ============================================================
# STARTUP AND SHUTDOWN
# ============================================================

@app.on_event("startup")
def initialize_services():
    try:
        result = ensure_default_admin()

        if result is False:
            print(
                "Default admin was not initialized. "
                "Check the database and backend configuration."
            )
        else:
            print("Default admin initialization completed.")

    except Exception as exc:
        print(
            "ADMIN INITIALIZATION ERROR:",
            type(exc).__name__,
            str(exc),
        )

    register_mdns_service_in_background()


@app.on_event("shutdown")
def shutdown_services():
    unregister_mdns_service()


# ============================================================
# HOME
# ============================================================

@app.get("/")
def home():
    return {
        "status": "success",
        "message": "Cognitrix API is running",
    }


# ============================================================
# HEALTH CHECK
# ============================================================

@app.get("/health")
def health():
    return {
        "status": "success",
        "message": "ok",
    }


# ============================================================
# DATABASE TEST
# ============================================================

@app.get("/test-db")
def test_database():
    connection = None
    cursor = None

    try:
        connection = get_connection()
        cursor = connection.cursor()

        cursor.execute("SELECT version();")
        result = cursor.fetchone()

        return {
            "status": "success",
            "message": "PostgreSQL connected successfully!",
            "database": result[0],
        }

    except Exception as exc:
        print(
            f"DATABASE TEST ERROR: {type(exc).__name__}: {exc}"
        )

        return {
            "status": "error",
            "message": "Could not connect to PostgreSQL.",
        }

    finally:
        if cursor is not None:
            cursor.close()

        if connection is not None:
            connection.close()

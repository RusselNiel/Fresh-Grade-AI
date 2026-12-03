"""Run alongside uvicorn to advertise Fresh Grade AI on the current Wi-Fi.
Install once: python -m pip install zeroconf
"""
import socket
import time
from zeroconf import ServiceInfo, Zeroconf

SERVICE_TYPE = '_freshgrade._tcp.local.'
SERVICE_NAME = 'Fresh Grade AI._freshgrade._tcp.local.'
PORT = 8000


def local_ip():
    # Does not send any packets; gets the current outbound interface address.
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
        try:
            sock.connect(('192.0.2.1', 80))
            return sock.getsockname()[0]
        except OSError:
            return socket.gethostbyname(socket.gethostname())


def main():
    print('Advertising Fresh Grade AI. Keep this terminal running.')
    while True:
        zc = Zeroconf()
        info = None
        try:
            ip = local_ip()
            info = ServiceInfo(
                type_=SERVICE_TYPE,
                name=SERVICE_NAME,
                addresses=[socket.inet_aton(ip)],
                port=PORT,
                server='freshgrade.local.',
                properties={'app': 'freshgrade'},
            )
            zc.register_service(info)
            print(f'Backend advertised at http://{ip}:{PORT}')
            # Refresh if laptop switches Wi-Fi while this process is running.
            while local_ip() == ip:
                time.sleep(3)
            print('Network changed; updating advertised address...')
        except KeyboardInterrupt:
            break
        except Exception as exc:
            print(f'mDNS advertisement error: {exc}')
            time.sleep(3)
        finally:
            if info is not None:
                try:
                    zc.unregister_service(info)
                except Exception:
                    pass
            zc.close()


if __name__ == '__main__':
    main()

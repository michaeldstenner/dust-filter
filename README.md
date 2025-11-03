# dust-filter
dust filter RPi code

# Hardware

The hardware build is based on a Raspberry Pi.  It was
built on a Pi 4, but it should run on anything.  The only taxing
operation is the plot generation, and it DOES generate plots all the
time so that a recent plot is available when requested.

The system was built for a JET AFS-1000B Dust Filter.  That system
(and many others) is a three-speed system.  The fan motor has three
taps (in addition to the common) into the motor windings, and applying
high voltage to one of those taps at a time produces three different
fan speeds.  Therefore, three relays can be used to energize one tap
at a time.  I used an Electronics-Salon power relay board; it's a Pi
hat with 3 relays.

For the dust sensor, I used a Shinyei PPD42NS Dust Sensor.  It
required a small amount of electronics, mostly to convert its 5V
signal to 3.3V for the Pi.  For me, this sensor has not held
calibration well, but this has not been a problem.  Basically, I just
adjust my thresholds every 6 months or so.  I *would not* expect this
system (or any system based on this sensor) to provide trustworthy and
reliable calibrated data about the amount of dust.  In my shop, I just
set the lowest threshold a bit above the ambient (clean) dust level.

## Hardware Tips

When I modified my JET dust filter, I disconnected the board (there is
a plug) and cut the wires going to it.  I replace the plug with a
standard one, and replace the panel that holds the board.  I can
pretty-easily revert if necessary.

I would recommend wiring in a 5-position rotary switch, where the "hot" can be connected to:
  1. nothing (manual off)
  2. the input to the relays on the Pi relay hat (auto)
  3. the "low" winding directly (manual low)
  4. the "medium" winding directly (manual medium)
  5. the "high" winding directly (manual high)

The software does provide this functionality through the web
interface, but it would be nice to have manual backups.  I did not do
this, but I wish I had.

# Dependencies

  - python3-yaml
  - python3-flask
  - python3-matplotlib
  - python3-pigpio
  - pigpiod

# Installation on Raspberry Pi

## Method 1: Debian Package (Recommended for Production)

1. **Build the package on your development machine:**
   ```bash
   make deb
   ```

2. **Copy to Raspberry Pi:**
   ```bash
   scp dist/DF2000-*.tar.gz pi@raspberrypi:~
   ```

3. **On the Raspberry Pi, build and install:**
   ```bash
   tar xzf DF2000-*.tar.gz
   cd DF2000-*/
   dpkg-buildpackage -us -uc
   sudo dpkg -i ../df2000_*.deb
   ```

4. **Start the service:**
   ```bash
   sudo systemctl start df2000
   sudo systemctl status df2000
   ```

The service will automatically start on boot after installation. This
solves the problem of having to SSH in and restart after power outages.

## Method 2: Manual/Development Installation

For development or manual operation:

```bash
# Run with mock hardware for testing
make test
# or
python3 -m dust_filter.core -M

# Run on real hardware (sensors and relays) locally
nohup python3 -m dust_filter.core &
```

# Configuration

Configuration files are loaded in order (later files override earlier ones):
1. Default configuration (in dust_filter/core.py)
2. `/etc/df2000.yaml` (system-wide)
3. `./df2000.yaml` (local directory)
4. Command-line arguments

Example configuration (`/etc/df2000.yaml`):
```yaml
sensor_gpio: 25
motor_gpios: [21, 26, 20]
poll: 5  # seconds between sensor reads
thresholds: [0.02, 0.04, 0.08, 0.16]  # dust ratio thresholds
mode: Auto  # Auto, Off, Low, Med, High
```

# Operation

The basic concept is that there are 3 dust filter states (0=off,
1=low, 2=med, 3=high).  There are 4 settable dust thresholds (0
through 3).  When the 60-second running average of the dust level
*exceeds* threshold N, the state will be increased to state N.  When
the running-average has been *below* threshold N for 5 minutes, the
state will be decreased to state N.  This approach provides fairly
rapid escalation (limited by the 60-second running average), slower
wind-down, and minimizes oscillation between states.

# Web Interface

Once running, access the web interface at:
```
http://<raspberry-pi-ip>:5000
```

The web interface allows you to:
- View current dust levels
- Monitor fan speed
- Switch between Auto/Manual modes
- Adjust threshold settings

Settings changed via the web interface (thresholds and mode) are
automatically persisted to `/var/lib/df2000/runtime-settings.yaml` and
will survive restarts.

# Service Management

After installing via the .deb package:

```bash
sudo systemctl start df2000    # Start the service
sudo systemctl stop df2000     # Stop the service
sudo systemctl restart df2000  # Restart the service
sudo systemctl status df2000   # Check service status
```

Logs are written to `/var/log/df2000/log/`
Data files are written to `/var/log/df2000/log/`

# Spacecraft Re-entry Simulator

MATLAB simulation of atmospheric re-entry trajectories, g-loads, and stagnation-point surface heating using Monte Carlo sampling, with validation against approximate Apollo 7 and STS-5 flight data.

## Files

- `Model.m` - Standalone script that runs the Monte Carlo simulation, prints summary statistics to the command window, and plots trajectory, g-force, and temperature spreads. Switch `selected_params` near the top of the file between `apollo7_params` (default) and `base_params`. When set to `apollo7_params`, it also runs a deterministic comparison against `apollo7_flight_estimates.csv`.
- `reentry_ui.m` - Interactive `uifigure` interface wrapping the same ODE and Monte Carlo solver. Adds a case selector for the Base Model, Apollo 7, and STS-5, along with parameter sliders, noise toggles, crew g-limit reference lines, and tabbed plots/results. Starts on `base_params` by default.
- `apollo7_flight_estimates.csv` - External CSV expected in the same folder as the scripts with columns `time_s` and `g_load_approx_g` (time relative to entry at 259:53:26). Used only for Apollo 7 calibration; if it is missing, both scripts skip the comparison with a warning.

## Model Summary

Both scripts solve a 3-DoF point-mass re-entry system with a fourth ODE tracking total aerodynamic g-load:

- Altitude rate: `dh/dt = v * sin(gamma)`
- Velocity rate: `dv/dt = -D/m - g(h) * sin(gamma)`
- Flight-path angle rate: `dgamma/dt = (L * cos(sigma)) / (m * v) + (v / (RE + h) - g(h) / v) * cos(gamma)`
- G-load rate: `dn/dt = n * ((2 / v) * dv/dt - (1 / H) * dh/dt)`, initialized with `n0 = sqrt(D0^2 + L0^2) / (m * g0)`

Equations are integrated with `ode45` (`RelTol = 1e-8`, `AbsTol = 1e-8`, `MaxStep = 1`) from `t = 0` to `3000 s`, stopping at 10 km altitude.

Key sub-models:

- Atmosphere and gravity: isothermal exponential pressure model (`T_iso = 250 K`, `P0 = 101325 Pa`, `R_air = 287.05 J/(kg*K)`), density via the ideal gas law, and inverse-square gravity (`RE = 6371 km`, `g0 = 9.80665 m/s^2`).
- Aerodynamics: constant `CD` and `CL` per run. `sigma` is fixed for the Base Model and STS-5 (`60 deg`), and linearly interpolated from a digitized roll schedule (`bank_time`, `bank_angle`) for Apollo 7.
- Monte Carlo sampling: seeded with `rng(42)` for reproducibility, defaulting to 100 runs. Sea-level pressure is perturbed with Gaussian noise (`sigma_P = 0.12`, multiplier clamped at `-0.5` so pressure stays positive). Initial flight-path angle noise (`sigma_g0`) defaults to `0` and can be turned on in either script.
- Heating and surface temperature: convective heat flux uses Sutton-Graves (`q_dot = C_heat * sqrt(rho / Rn) * v^3`, emissivity `0.85`).
  - Capsule mode (`Model.m`, plus Base Model and Apollo 7 in `reentry_ui.m`): `Rn = 2.5 m`, `C_heat = 1.7415e-4`, steady-state radiative equilibrium `T = (q_dot / (epsilon * sigma_SB))^(1/4)`.
  - STS-5 RCC mode (`reentry_ui.m` only): `Rn = 1.341 m`, `C_heat = 1.74153e-4`, transient lumped-capacitance ODE `dT/dt = (q_in - epsilon * sigma_SB * T^4) / C_A` using a `pchip` spline of `q_dot(t)`, RCC properties (`rho = 1580 kg/m^3`, `cp = 712 J/(kg*K)`, thickness `6.35 mm`), `T_initial = 275 K`, and a `1920 K` (`1646.85 C`) temperature limit line.

## Preset Cases

- Base Model: generic LEO blunt capsule (`m = 5500 kg`, `S = 12.0 m^2`, `CD = 1.35`, `CL = 0.35`, `h0 = 120 km`, `v0 = 7800 m/s`, `gamma0 = -2 deg`).
- Apollo 7: entry parameters (`m = 5608.26 kg`, `S = 12.02 m^2`, `CD = 1.27372`, `CL = 0.388486`, `h0 = 121.92 km`, `v0 = 7877.98 m/s`, `gamma0 = -2.072 deg`) and an approximate roll profile based on the NASA Apollo 7 Mission Report. Calibration compares the nominal run against `apollo7_flight_estimates.csv` as well as reference peaks (`3.33 g` at `463 s`).
- STS-5 (`reentry_ui.m` only): Shuttle parameters (`m = 203776 lb`, `S = 249.91 m^2`, `CD = 0.876`, `CL = 0.962`, `h0 = 121.92 km`, `v0 = 7500 m/s`, `gamma0 = -1.2 deg`, `sigma = 60 deg`). Approximate flight trajectory and RCC inner mould line temperatures from NASA-TM-88278 and NASA N85-16979 are built directly into the script.

## Using `reentry_ui.m`

Tabs on the left show:

- Validation/Calibration (`Apollo 7 Calibration` or `STS-5 Validation`, hidden for the Base Model).
- `G-Force & Temp` with a status banner checking peak deceleration against approximate crew limits (`5 g` sustained, `8 g` emergency peak).
- `Trajectories` showing altitude, velocity, and flight-path angle (with NASA STS-5 points overlaid when STS-5 is selected).
- `Results` with text summaries of Monte Carlo statistics, g-limit exceedance counts, and validation errors.

Controls on the right include the model selector, noise and overlay checkboxes, sliders for `N` (10-500), `sigma_P` (0-30%), `sigma_g0` (0-1 deg), `h0`, `v0`, `gamma0`, `m`, `S`, `CD`, `CL`, and `sigma` (hidden for Apollo 7 because it uses the roll schedule), plus `Run Simulation` and `Reset Defaults`. Auto-update on slider release is off by default.

On the Apollo 7 case, the `Apollo 7 Calibration` tab always compares the nominal Apollo 7 parameters (plus an optional stochastic pressure overlay) and only refreshes when the case, `N`, `sigma_P`, or noise toggle changes. Edits to vehicle/entry sliders show up in the `G-Force & Temp` and `Trajectories` tabs. The `STS-5 Validation` tab updates live with all slider changes.

## Running

Open the folder in MATLAB and run either script: 
- Model.m
- reentry_ui.m

No external toolboxes are required (only base MATLAB ODE, interpolation, table, and UI figure functions).

## Assumptions and Limitations

- Non-rotating spherical Earth and isothermal exponential atmosphere.
- Constant `CD` and `CL` across the entire descent (no Mach or angle-of-attack dependence).
- Apollo 7 bank-angle curve and flight comparison CSV are approximate readings from report figures, and STS-5 assumes a constant 60 deg bank angle.
- The STS-5 thermal model treats the RCC wall as a uniform lumped mass with no through-thickness conduction lag relative to the inner mould line measurements.

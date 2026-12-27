<div align="center">
    <img src="hero.png">
</div>

# Overview

Show Me The Logos is a plugin for Grand Theft Auto VI that changes the behavior of district logos to appear every time a district is entered rather than only the first time.

### **NO game files are included. This mod is strictly for use with legally-obtained copies of the game. Grand Theft Auto VI and all assets used are trademarked properties of Take-Two Interactive.**

### Requirements
- Game Build 1.0.2.1
- VISE (any somewhat recent version)
- Any Runner (native runners need additional testing, Tequila should work in 1.0.1)

# Installing
### Easy/Automated Install
Download the plugin through [vise.website's](https://vise.website/mod/show-me-the-logos) mod hub introduced with VISE 1.0.0, available in the Vise Manager app.

### Manual Install
Download ```show-me-the-logos.asi``` from the latest [Release](https://github.com/rubidadium/show-me-the-logos/releases) and place it into your VISE ```/plugins``` folder.

# Building
### Prerequisites
- Windows x64, Git, and CMake 3.24 or later.
- [Visual Studio Build Tools](https://visualstudio.microsoft.com/downloads/) with the **Desktop development with C++** workload.

### Building the ASI

From the repository root, after installing the prerequisites:

```powershell
git clone --depth 1 --branch v1.0.1 https://github.com/letilav0/VISE.git third_party/VISE
cmake -S . -B build
cmake --build build --config Release
```

The compiled .asi file can be found in ```build/Release```
# Archivematica Multi-Arch Docker Deployment (Unofficial)

Hi there! This is an unofficial, multi-architecture, Docker-compose setup for Archivematica (1.18.x).

This project is designed to help you get Archivematica up and running for testing and development with minimal headaches. This should work no matter you are on a standard Linux server, a Windows machine using WSL2, or a newer Mac with an Apple Silicon (M1/M2/M3) chip. 

## 1. Why rebuild from the official Docker setup?

The official Archivematica Docker images are incredibly versatile, but they are primarily geared toward specific production environments. I found conservators needing a setup that:

i. Uses an .env file: So you can easily change passwords, ports, and settings in one place without having to rewrite complex configuration files.

ii. Supports multiple architectures: Standard setups often fail on Apple Silicon (ARM64) or Windows WSL2. This build natively accommodates different CPUs.

iii. Simplifies the startup: By combining initialization scripts directly into the Docker process, you don't need to run separate database-setup containers.

What this is **NOT** intended to be:

This is not an enterprise-ready, plug-and-play production release. It is a stepping stone—a "semi-production" build meant for single-machine development, testing, and configuration. If you are deploying Archivematica for a massive, mission-critical institutional archive, please consult the official deployment documentation and properly test your infrastructure first!

## 2. A Personal Note

This repository is purely a side project. I am not making a long-term commitment to maintain, update, or provide ongoing support for this codebase forever.

In truth, this project was born out of serendipity. I realized that my background and understanding of computer science could be used to solve some of the frustrating technical roadblocks faced by digital conservators and archivists. Digital preservation is incredibly important work, but the software required to do it can be notoriously difficult to install.

If this tool helps a conservator spend less time fighting with the command line and more time actually preserving digital heritage, then it has done its job.

## 3. Installation Guide

This guide assumes you have Docker Desktop (for Mac/Windows) or Docker Engine (for Linux) installed, along with git and make (the better with vs code). You should also know how to interact with terminal and command lines. If not, you should consult your IT technician or Internet resources.

### Step 1: Download the Project

First, grab the offical archivematica code in your terminal:
```bash
git clone https://github.com/artefactual/archivematica.git --branch qa/1.x --recurse-submodules
```

Then, move inside the directory:
```bash
cd archivematica
```

Next, grab the code from this project:
```bash
git clone https://github.com/hookycodes/am-production.git
```

Moving inside:
```bash
cd am-production
```

### Step 2: Set up your settings file

We use a hidden file called .env to store all your settings (like passwords and folder locations). I've provided a template called .env.example. Make a copy of it:
```bash
cp .env.example .env
```

Tip: Open the .env file in a text editor, or vs code. If you are on Mac or Windows, you might want to check the TARGET_PLATFORM and USER_ID settings.

## Step 3: Build and Start (The Easy Way)

If you just want to get everything running immediately with default settings, I have included a command that builds the system, creates the databases, and turns everything on:
```bash
make quickstart
```

(Note: The very first time you run this, it might take 10–15 minutes. It is downloading large operating systems and compiling software. Go grab a coffee!)
Alternative: Step-by-Step for Specific Environments

If make quickstart doesn't fit your needs, or you want more control based on your computer type:

For Apple Mac (M1/M2/M3/M4 Silicon):
```bash
make build-arm64
make up
make init-db
```

For Windows (WSL2) or standard Intel/AMD Linux:
```bash
make build-amd64
make up
make init-db
```

Step 4: Access the System

Once the terminal says everything is ready, open your web browser and go to:

    Dashboard: http://localhost:8000

    Storage Service: http://localhost:8001

Default Login:

    Username: admin

    Password: admin (You can change this in your .env file!)

## 4. Frequently Asked Questions (FAQ)

Q: Where are my uploaded files actually being stored?
A: By default, they are hidden away inside "Docker Volumes" (internal storage managed by Docker). If you want to easily see the files on your actual computer, open your .env file, find the line that says STORAGE_STRATEGY=docker-managed, and change it to STORAGE_STRATEGY=local-bind. Then, make sure you create the folders listed under the LOCAL BIND MOUNT PATHS section in the .env file.

Q: How do I turn the system off?
A: Run this command:
```bash
make down
```

This stops the servers, but keeps your data safe. The next time you type make up, everything will be right where you left it.

Q: I messed everything up. How do I completely wipe the system and start fresh?
A: WARNING: This deletes all your data and databases! If you are absolutely sure, run:
```bash
make clean-volumes
```

Q: How do I check if everything is running correctly?
A: You can check the health of all the moving parts (Databases, Nginx, Gearman, etc.) by running:
```bash
make health-check
```

To see a live feed of what the system is doing behind the scenes, type:
```bash
make logs
```

Q: Why does my screen say "Waiting for MySQL to be ready"?
A: Archivematica relies on a database. Sometimes the database takes a minute or two to wake up, especially on older computers. The system is programmed to patiently wait for it before starting the web interface.

## 5. Credits and License

All core software, concepts, and underlying code belong to Artefactual Systems and the incredible Archivematica community.

    Official Archivematica Website: archivematica.org

    Official GitHub: github.com/artefactual/archivematica

License
To respect the original authors and the open-source nature of this software, this deployment repository is licensed under the GNU Affero General Public License v3.0 (AGPLv3). See the LICENSE file for more details.

Disclaimer: This software is provided "as is", without warranty of any kind. Please do not use this in a critical production environment without proper testing and backups.

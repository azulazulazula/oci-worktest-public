terraform {
  required_version = "~> 1.14"

  backend "gcs" {
    prefix = "state/drupal-test"
  }

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}

variable "project_id" {
  type = string
}

provider "google" {
  project = var.project_id
  region  = "us-west1"
}

resource "google_compute_network" "test" {
  name                    = "drupal-test"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "test" {
  name          = "drupal-test"
  region        = "us-west1"
  network       = google_compute_network.test.id
  ip_cidr_range = "10.43.10.0/24"
}

resource "google_compute_firewall" "iap_ssh" {
  name          = "drupal-test-iap-ssh"
  network       = google_compute_network.test.name
  source_ranges = ["35.235.240.0/20"]
  target_tags   = ["drupal-test"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

resource "google_compute_instance" "drupal" {
  name                      = "drupal-test"
  machine_type              = "e2-micro"
  zone                      = "us-west1-b"
  tags                      = ["drupal-test"]
  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 20
      type  = "pd-standard"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.test.id
  }

  metadata = {
    enable-oslogin = "TRUE"
  }
}

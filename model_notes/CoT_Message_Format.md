# Cursor on Target (CoT) Message Format

Cursor on Target (CoT) is an XML-based schema designed for the real-time sharing of situational awareness data. This document outlines all the standard fields and attributes of a CoT message, based on the authoritative MITRE schemas (v2.0) found in the ATAK source code (`takcot/mitre/`).

## 1. The Root Element: `<event>`

The `<event>` tag is the root wrapper for every CoT message. It encapsulates "what", "when", and "where".

### Attributes of `<event>`
| Attribute | Required | Type | Description |
| :--- | :--- | :--- | :--- |
| **`version`** | Yes | `decimal` | Schema version (must be `2.0` or higher). |
| **`uid`** | Yes | `string` | A globally unique identifier for this specific piece of information. Several updates may use the same UID; the latest by timestamp overwrites previous ones. |
| **`type`** | Yes | `string` | A hierarchical, dash-delimited string detailing what the object is (e.g., `a-h-G` for Atom-Hostile-Ground). See **The `type` Attribute Taxonomy** below. |
| **`time`** | Yes | `dateTime` | The time the event was generated (e.g., `2002-10-05T17:01:14.00Z`). |
| **`start`** | Yes | `dateTime` | The start of the validity interval for this event. |
| **`stale`** | Yes | `dateTime` | The end of the validity interval. After this time, the event should be dropped or considered expired. |
| **`how`** | Yes | `string` | A character-character hint on how the coordinates were generated. Format: `<origin>-<method>`. See **`how` Options** below. |
| **`access`** | No* | `string` | Classification level (e.g., Unclassified, NATO Restricted, Secret). *Required in some sub-schemas or MIL-STD-6090 profiles. |
| **`qos`** | No | `string` | Quality of Service. Format: `<priority>-<overtaking>-<assurance>`. Example: `1-r-c`. See **`qos` Options** below. |
| **`opex`** | No | `string` | Indicates if the event is part of an operation (`o-<name>`), exercise (`e-<nickname>`), or simulation (`s-<nickname>`). |
| **`caveat`** | No | `string` | Dissemination controls (e.g., `CUI`, `NOFORN`, `REL TO`). |
| **`releasableto`**| No | `string` | Comma-separated 3-digit country codes (e.g., `GBR, FRA`). |

#### `how` Options:
*   **Human Entered (`h-`)**:
    *   `h-e`: Estimated (a swag by the user)
    *   `h-c`: Calculated (by hand)
    *   `h-t`: Transcribed (from voice/paper)
    *   `h-p`: Cut and paste
    *   `h-g-i-g-o`: Highly suspect / garbage-in-garbage-out
*   **Machine Generated (`m-`)**:
    *   `m-g`: Derived from GPS receiver
    *   `m-i`: Mensurated from imagery
    *   `m-m`: Magnetic source
    *   `m-n`: Inertial Navigation System (INS)
    *   `m-s`: Simulated
    *   `m-c`: Configured (from a config file)
    *   `m-r`: Relayed
    *   `m-p`: Predicted (from a tracker)
    *   `m-f`: Fused from multiple sources

#### `qos` Options (Format: `priority-overtaking-assurance`):
*   **Priority**: `0` (lowest) to `9` (highest).
*   **Overtaking**:
    *   `r`: Replace (new event replaces old event)
    *   `f`: Follow (preserves event order)
    *   `i`: Independent
*   **Assurance**:
    *   `g`: Guaranteed delivery
    *   `d`: Deadline (drop only after stale time)
    *   `c`: Congestion (drop when link congestion encountered)

---

## 2. The Spatial Element: `<point>`

The `<point>` tag is the only required child element of `<event>`. It defines the physical location of the object.

### Attributes of `<point>`
| Attribute | Required | Type | Description |
| :--- | :--- | :--- | :--- |
| **`lat`** | Yes | `decimal` | Latitude (WGS-84), from -90.0 to +90.0. |
| **`lon`** | Yes | `decimal` | Longitude (WGS-84), from -180.0 to +180.0. |
| **`hae`** | Yes | `decimal` | Height Above Ellipsoid (WGS-84) in meters. |
| **`ce`** | Yes | `decimal` | Circular Error in meters (1-sigma error of the lat/lon). Often used simply as a radius for reservations. |
| **`le`** | Yes | `decimal` | Linear Error in meters (1-sigma error of the HAE). |

---

## 3. The Detail Element: `<detail>`

The `<detail>` node is an optional child of `<event>` that acts as a generic bucket for domain-specific schemas. Several standardized tags are routinely nested inside `<detail>`:

### A. `<contact>`
Used for human-to-human communication parameters.
*   **`callsign`**: Voice callsign.
*   **`freq`**: Radio frequency in MHz.
*   **`modulation`**: Radio modulation (e.g., `am`, `fm`, `sincgars`).
*   **`email`**: Email address.
*   **`phone`**: Phone number.
*   **`dsn`**: DSN number.
*   **`hostname`**: DNS-resolvable hostname.

### B. `<track>`
Used to represent an object's motion vector in 3D space.
*   **`course`**: Direction of motion with respect to true north (0-360 degrees).
*   **`speed`**: Magnitude of motion in meters per second (3D speed, not ground speed).
*   **`slope`**: Vertical component of motion vector (-90 to +90 degrees). Negative is downward.
*   **`eCourse`, `eSpeed`, `eSlope`**: 1-sigma Gaussian errors for the respective fields.

### C. `<remarks>`
Contains free-text information or conversations.
*   **`source`**: Identifies the source of the remark.
*   **`time`**: Time the remark was added.
*   **`to`**: Intended recipient UID.
*   **`keywords`**: Comma-separated tracking keywords for conversation threads.
*   *(Text Content)*: The body of the `<remarks>` node contains the actual message string.

### D. `<uid>`
A place for various systems to record their own internal tracking IDs for this specific CoT event.
*   Systems add custom attributes (e.g., `FBCB2="12345"`). 

### E. `<_flow-tags_>`
Contains fingerprints/timestamps from every routing system that processed the CoT event.
*   Attribute names are system names (e.g., `adocs`, `tadilj`).
*   Attribute values are the `dateTime` the event was processed by that system.

### F. `<spatial>`
Carries the physical orientation/attitude of a moving body (primarily aircraft).
*   **`<attitude>`**: Contains `roll`, `pitch`, `yaw` (in degrees) and their respective errors (`eRoll`, `ePitch`, `eYaw`).
*   **`<spin>`**: The first derivatives of attitude. Contains `roll`, `pitch`, `yaw` (in degrees per second) and their errors.

### Other Notable `<detail>` Tags
*   **`<request>`**: For taskings and supply requests.
*   **`<shape>`**: For describing custom geometry (polygons, ellipses) linked to the CoT event.
*   **`<sensor>`**: Details regarding a sensor's field of view (FOV), azimuth, and elevation.
*   **`<link>`**: Connects this CoT event to another UID (e.g., parent-child relationships between units or drawing groupings).
*   **`<image>`**: Pointers to associated imagery files.

---

## 4. The `type` Attribute Taxonomy

Based on the MITRE `types.txt` and ATAK extensions, the `type` string is a hierarchically organized, dash-delimited (`-`) representation of the event's classification.

### A. Root Types (First Position)
*   **`a`**: **Atoms** - Physical entities (troops, vehicles, facilities).
*   **`b`**: **Bits** - Data, mappings, or meta-information (imagery, weather, alarms).
*   **`r`**: **Reservation / Restriction** - Notices about areas for deconfliction.
*   **`t`**: **Tasking** - Requests or orders.
*   **`c`**: **Capability** - Capabilities applied to an area.
*   **`y`**: **Reply** - Responses to taskings.
*   **`u`**: **User Defined** - *(ATAK Specific)* Drawings, custom shapes, and UI elements.

### B. Atoms Taxonomy (`a-<affiliation>-<dimension>-<function>`)
Integrates heavily with the MIL-STD-2525 tactical symbol framework.
*   **Affiliation (2nd Position):**
    *   `p` (Pending), `u` (Unknown), `a` (Assumed friend), `f` (Friend), `n` (Neutral), `s` (Suspect), `h` (Hostile), `j` (Joker), `k` (Faker), `o` (None specified), `x` (Other).
*   **Battle Dimension (3rd Position - Upper Case):**
    *   `P` (Space), `A` (Air), `G` (Ground), `S` (Sea Surface), `U` (Sea Subsurface), `X` (Other).
*   **Function (4th+ Position - Upper Case):** 
    *   Maps to MIL-STD-2525 function fields (e.g., `U-C` for Unit-Combat).

### C. Bits Taxonomy (`b-<dimension>-...`)
*   **`b-i` (Imagery):** `e` (Electro-optical), `i` (Infrared), `v` (Video), `t` (Topographic map).
*   **`b-m` (Mapping):** `p` (Designated point), `r` (Route), `w` (Waypoints), `s` (Sensor point of interest, e.g., `b-m-p-s-p-i`).
*   **`b-a` (Aggregate):** Represents a container.
*   **`b-d` (Sensor Detection):** `s` (Seismic), `a` (Acoustic), `m` (Motion).
*   **`b-l` (Alarms):** `c` (CBRNE), `f` (Fire), `m` (Meteorological).
*   **`b-w` (Weather)**
*   **`b-r` (Report)**

### D. Tasking (`t-...`) & Reply (`y-...`)
*   **Tasking (`t-<type>`):** `a` (Air), `s` (Surveillance), `c` (Chip/image request), `k` (Strike), `m` (Mensurate).
*   **Reply (`y-<classification>`):** `a` (Ack), `s` (Status), `c` (Complete).

### E. ATAK User-Defined Shapes (`u-d-...`)
Found in the ATAK source code, used for drawing features on the map:
*   `u-d-p`: Generic point / reference point
*   `u-d-r`: Rectangle shape
*   `u-d-c-c`: Circle shape (center point)
*   `u-d-f`: Free-form drawn shape
*   `u-d-v`: Vehicle shape placement

# Generate stop locations from client terrain

Only discovering an area completes a stop, so every stop must be walkable ground that belongs to its area. We generate these locations from the client's terrain files and keep a small list of hand corrections, instead of reusing Legacy Forever's points: of the 580 areas on zone maps in build 1.60.1.71427, 45 have no point there and 99 have one outside the area's own terrain. The cost is a generator to rerun when the client's maps change.

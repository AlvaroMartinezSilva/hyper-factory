# Energy and heat design

Keep joules and watts dimensionally distinct, account for tick duration, native flow limits, availability and bounded buffers. Energy consumers cannot progress before energy is actually received. Separate sources and sinks; netting them in a single balance may hide blackout and priority errors. Fuel input, burnt results, efficiency, heat capacity, temperature, fluid state and emissions must be explicit, with no synthetic energy from averaging.

Solar depends on surface and time; Py wind, tidal and other generation may depend on scripted or environmental state. Boilers, turbines, accumulators and heat networks require native oracle experiments, including partial load and delay. Electric interface availability is evidence of an API mechanism, not equivalence to native networks. Any nonrepresentable behavior is rejected until a versioned adapter and comparison exist. No energy engine is implemented or validated.

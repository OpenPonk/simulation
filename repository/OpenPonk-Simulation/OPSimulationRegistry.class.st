"
Registry mapping open diagram controllers to their active simulation windows. Prevents duplicate simulation windows for the same diagram controller without scanning all instances, and prunes closed windows automatically on lookup.
"
Class {
	#name : 'OPSimulationRegistry',
	#superclass : 'OPDiagramWindowRegistry',
	#category : 'OpenPonk-Simulation-Simulation',
	#package : 'OpenPonk-Simulation',
	#tag : 'Simulation'
}

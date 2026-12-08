Extension { #name : 'OPDiagramTheme' }

{ #category : '*OpenPonk-Simulation' }
OPDiagramTheme >> simulationAccentColor [

	^ Color fromHexString: (self isDark
			   ifTrue: [ 'FFA94D' ]
			   ifFalse: [ 'E67E22' ])
]

{ #category : '*OpenPonk-Simulation' }
OPDiagramTheme >> simulationActiveColor [

	^ self isDark
		  ifTrue: [ Color fromHexString: 'FFA94D' ]
		  ifFalse: [ Color orange ]
]

{ #category : '*OpenPonk-Simulation' }
OPDiagramTheme >> simulationActorFillColor [

	^ self adaptFillColor: Color lightOrange lighter
]

{ #category : '*OpenPonk-Simulation' }
OPDiagramTheme >> simulationResetColor [

	^ Color fromHexString: (self isDark
			   ifTrue: [ 'FF6B6B' ]
			   ifFalse: [ 'D9534F' ])
]

{ #category : '*OpenPonk-Simulation' }
OPDiagramTheme >> simulationTokenBorderColor [

	^ self canvasColor
]

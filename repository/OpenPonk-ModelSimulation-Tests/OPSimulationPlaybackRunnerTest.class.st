"
Verifies non-blocking background stepping, semaphore wake-up on stop, generation isolation, step limits, and custom step dispatch in OPSimulationPlaybackRunner.
"
Class {
	#name : 'OPSimulationPlaybackRunnerTest',
	#superclass : 'TestCase',
	#instVars : [
		'runner'
	],
	#category : 'OpenPonk-ModelSimulation-Tests-Simulators',
	#package : 'OpenPonk-ModelSimulation-Tests',
	#tag : 'Simulators'
}

{ #category : 'running' }
OPSimulationPlaybackRunnerTest >> setUp [

	super setUp.
	runner := OPSimulationPlaybackRunner new
]

{ #category : 'running' }
OPSimulationPlaybackRunnerTest >> tearDown [

	runner ifNotNil: [ runner stop ].
	runner := nil.
	super tearDown
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testDefaultCallbacksAreSafeOnFreshRunner [

	| defaultRunner checksRemaining completedSemaphore |
	defaultRunner := OPSimulationPlaybackRunner new.
	defaultRunner start.
	self deny: defaultRunner isRunning description: 'Fresh runner default canContinue must prevent starting'.

	checksRemaining := 3.
	completedSemaphore := Semaphore new.
	defaultRunner
		delay: 1;
		canContinue: [
				checksRemaining > 0
					ifTrue: [
							checksRemaining := checksRemaining - 1.
							true ]
					ifFalse: [ false ] ];
		onStopped: [ :delayMs :maxSteps | completedSemaphore signal ];
		start.
	self deny: (completedSemaphore waitTimeoutSeconds: 2) description: 'Default no-op stepBlock must complete cleanly'
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testStartGuardsNonSteppableZeroMaxStepsAndAlreadyRunning [

	| stepCount startedCount waitingSemaphore |
	stepCount := 0.
	startedCount := 0.
	runner
		canContinue: [ false ];
		onStep: [ stepCount := stepCount + 1 ];
		onStarted: [ :delayMs :maxSteps | startedCount := startedCount + 1 ].

	runner start.
	self assert: startedCount equals: 0.
	self deny: runner isRunning description: 'Non-steppable runner must not start'.

	runner canContinue: [ true ].
	runner startWithDelayBlock: [ 10 ] maxSteps: 0.
	self assert: startedCount equals: 0.
	self deny: runner isRunning description: 'Zero maxSteps must not start runner'.

	waitingSemaphore := Semaphore new.
	runner
		stepCycleWaiter: [ :elapsedMs :delayMs :waitSemaphore |
				waitingSemaphore signal.
				waitSemaphore waitTimeoutMilliseconds: 5000 ];
		startWithDelayBlock: [ 10 ] maxSteps: 5.
	self deny: (waitingSemaphore waitTimeoutSeconds: 2) description: 'Runner must start and enter wait cycle'.
	runner start.
	self assert: startedCount equals: 1.
	runner stop.
	self assert: stepCount equals: 1
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testStartRunsStepsThroughStepRunnerAndNotifiesCompletion [

	| remainingSteps executedSteps dispatchedCount startedEvents stoppedEvents completedSemaphore |
	remainingSteps := 3.
	executedSteps := 0.
	dispatchedCount := 0.
	startedEvents := OrderedCollection new.
	stoppedEvents := OrderedCollection new.
	completedSemaphore := Semaphore new.

	runner
		delay: 15;
		stepRunner: [ :aBlock |
				dispatchedCount := dispatchedCount + 1.
				aBlock value ];
		stepCycleWaiter: [ :elapsedMs :delayMs :waitSemaphore |  ];
		canContinue: [ remainingSteps > 0 ];
		onStep: [
				remainingSteps := remainingSteps - 1.
				executedSteps := executedSteps + 1 ];
		onStarted: [ :delayMs :maxSteps | startedEvents add: delayMs -> maxSteps ];
		onStopped: [ :delayMs :maxSteps |
				stoppedEvents add: delayMs -> maxSteps.
				completedSemaphore signal ].

	runner start.
	self deny: (completedSemaphore waitTimeoutSeconds: 2) description: 'Playback runner must finish and notify onStopped'.
	self assert: executedSteps equals: 3.
	self assert: dispatchedCount equals: 4.
	self assert: startedEvents asArray equals: { (15 -> nil) }.
	self assert: stoppedEvents asArray equals: { (15 -> nil) }.
	self deny: runner isRunning description: 'Runner must report not running after natural completion'
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testStartWithMaxStepsStopsAtLimitAndDefaultWaiterWorks [

	| executedSteps completedSemaphore |
	executedSteps := 0.
	completedSemaphore := Semaphore new.
	runner
		delay: 1;
		canContinue: [ true ];
		onStep: [ executedSteps := executedSteps + 1 ];
		onStopped: [ :delayMs :maxSteps | completedSemaphore signal ].

	self assert: runner delay equals: 1.
	self assert: runner stepRunner isNotNil description: 'Runner must have a default stepRunner'.
	self assert: runner stepCycleWaiter isNotNil description: 'Runner must have a default stepCycleWaiter'.

	runner startWithDelayBlock: [ 1 ] maxSteps: 2.
	self deny: (completedSemaphore waitTimeoutSeconds: 2) description: 'Bounded run must stop at maxSteps'.
	self assert: executedSteps equals: 2.
	self deny: runner isRunning description: 'Runner must stop cleanly after reaching maxSteps'
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testStepDispatcherWaitsForAsyncCompletionAndUnblocksOnStop [

	| deferredQueue queuedSemaphore enteredDelayWait remainingSteps stoppedCount |
	deferredQueue := OrderedCollection new.
	queuedSemaphore := Semaphore new.
	enteredDelayWait := false.
	remainingSteps := 1.
	stoppedCount := 0.

	runner
		delay: 5000;
		stepDispatcher: [ :aBlock |
				deferredQueue addLast: aBlock.
				queuedSemaphore signal ];
		stepCycleWaiter: [ :elapsedMs :delayMs :waitSemaphore |
				enteredDelayWait := true.
				waitSemaphore waitTimeoutMilliseconds: 5000 ];
		canContinue: [ remainingSteps > 0 ];
		onStep: [ remainingSteps := remainingSteps - 1 ];
		onStopped: [ :delayMs :maxSteps | stoppedCount := stoppedCount + 1 ].

	[
		runner start.
		self deny: (queuedSemaphore waitTimeoutSeconds: 2) description: 'Runner must queue the step on stepDispatcher'.
		self assert: deferredQueue size equals: 1.
		self deny: enteredDelayWait description: 'Runner must wait for dispatched step completion before entering delay wait'.

		deferredQueue removeFirst value.
		self assert: remainingSteps equals: 0.
		self deny: (queuedSemaphore waitTimeoutSeconds: 2) description: 'Runner must dispatch onStopped immediately after final step'.
		deferredQueue removeFirst value.

		self deny: enteredDelayWait description: 'Completing on final step must skip stepCycleWaiter completely'.
		self deny: runner isRunning description: 'Runner must be stopped after final step completes'.
		self assert: stoppedCount equals: 1.

		"Stopping while a dispatched step is still queued must unblock wait and ignore stale queued block"
		remainingSteps := 2.
		runner start.
		self deny: (queuedSemaphore waitTimeoutSeconds: 2) description: 'Second run must queue its first step'.
		runner stop.
		self deny: runner isRunning description: 'Stop must halt runner immediately while waiting on dispatched step'.
		deferredQueue removeFirst value.
		self assert: remainingSteps equals: 2 ] ensure: [ runner stop ]
]

{ #category : 'tests' }
OPSimulationPlaybackRunnerTest >> testStopWakesWaitSemaphoreImmediatelyWithoutExecutingExtraSteps [

	| stepCount waitingSemaphore stoppedEvents |
	stepCount := 0.
	waitingSemaphore := Semaphore new.
	stoppedEvents := OrderedCollection new.

	runner
		delay: 5000;
		canContinue: [ true ];
		onStep: [ stepCount := stepCount + 1 ];
		stepCycleWaiter: [ :elapsedMs :delayMs :waitSemaphore |
				waitingSemaphore signal.
				waitSemaphore waitTimeoutMilliseconds: delayMs ];
		onStopped: [ :delayMs :maxSteps | stoppedEvents add: delayMs -> maxSteps ].

	runner start.
	self deny: (waitingSemaphore waitTimeoutSeconds: 2) description: 'Runner must enter wait cycle after first step'.
	self assert: runner isRunning description: 'Runner must report running while waiting between steps'.
	runner stop.
	self deny: runner isRunning description: 'Stop must mark runner as not running immediately'.
	self assert: stepCount equals: 1.
	self assert: stoppedEvents asArray equals: { (5000 -> nil) }
]

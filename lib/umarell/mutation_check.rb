# frozen_string_literal: true

module Umarell
  # A run of some specs with one mutant in place, or with none
  MutationJob = Data.define(:mutant, :specs) do
    # The order the specs run in does not make another selection
    def selection
      specs.to_set
    end

    def pass?(sandbox)
      mutant.in(sandbox) { yield(specs, sandbox) }
    end
  end

  # The unmutated state, for the run that shows the specs pass in a sandbox
  module Unmutated
    def self.in(_sandbox)
      yield
    end
  end

  # How many of the mutants with specs to run have a verdict, told to a callable each time it changes. Workers count
  # at the same time: under the lock, the counts it tells never go down
  class MutantCount
    def initialize(total, tried)
      @total = total
      @tried = tried
      @done = 0
      @lock = Mutex.new
    end

    def start
      @tried.call(@done, @total)
    end

    def add
      @lock.synchronize { @tried.call(@done += 1, @total) }
    end
  end

  # Runs the specs of each mutant in sandboxes, several at a time, and tells which mutants no spec noticed
  class MutationCheck
    def initialize(mutants, coverage, tried: ->(_done, _total) {})
      @jobs = mutants.map { |mutant| MutationJob.new(mutant, coverage.specs_for(mutant)) }
      @killed = {}
      @failing = Set.new
      @count = MutantCount.new(runnable.size, tried)
    end

    # Each mutant with its verdict: true when its specs failed, false when they passed, nil when it has none, and
    # :unproven when they fail without it too. Nil when every selection fails without a mutant.
    # The block runs specs in a sandbox and says whether they pass
    def call(sandboxes, &)
      run_all(sandboxes, &)
      return if @failing.any? && @failing.size == baselines.size

      @jobs.map { |job| [job.mutant, verdict(job)] }
    end

    private

    def verdict(job)
      @failing.include?(job.selection) ? :unproven : @killed[job]
    end

    def run_all(sandboxes, &)
      @count.start
      jobs = baselines + runnable
      queue = Queue.new(jobs).close
      sandboxes.first(jobs.size).map { |sandbox| worker(queue, sandbox, &) }.each(&:join)
    end

    def runnable
      @jobs.reject { |job| job.specs.empty? }
    end

    def baselines
      runnable.uniq(&:selection).map { |job| job.with(mutant: Unmutated) }
    end

    # A worker that raises leaves nothing to the others, and raises again at the join
    def worker(queue, sandbox, &)
      Thread.new do
        Thread.current.report_on_exception = false
        sandbox.sync
        work(queue, sandbox, &)
      ensure
        queue.clear
      end
    end

    def work(queue, sandbox, &)
      while (job = queue.pop)
        record(job, job.pass?(sandbox, &)) unless @failing.include?(job.selection)
        @count.add unless job.mutant == Unmutated
      end
    end

    def record(job, passed)
      if job.mutant == Unmutated
        @failing << job.selection unless passed
      else
        @killed[job] = !passed
      end
    end
  end
end

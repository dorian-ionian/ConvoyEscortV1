@echo off
:10
ucc server ONS-Torlan?game=ConvoyEscortV1.ConvoyEscortGame?Mutator=ServerBrowserGametypeOverrideV1.MutServerBrowserGametypeOverride -ini=UT2004ConvoyEscort.ini -log=ConvoyEscort_server.log
copy ConvoyEscort_server.log ConvoyEscort_servercrash.log
goto 10

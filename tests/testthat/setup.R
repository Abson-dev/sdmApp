# Draw on a null device, so that tests do not write Rplots.pdf in the
# working directory.
grDevices::pdf(NULL)
test_device <- grDevices::dev.cur()
